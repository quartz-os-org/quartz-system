"""Prepare pinned component sources and build their quartz integration."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parent
NAME = re.compile(r"[a-z0-9][a-z0-9-]*")
PATCH = re.compile(r"[0-9]{4}-[A-Za-z0-9._-]+\.patch")
COMMIT = re.compile(r"[0-9a-f]{40}")


def lines(path):
    return [line for raw in path.read_text().splitlines()
            if (line := raw.strip()) and not line.startswith("#")]


def component(name, directory):
    url, commit = lines(directory / "upstream")
    if not url.startswith("https://") or not COMMIT.fullmatch(commit):
        raise ValueError(f"{name}: expected an HTTPS upstream URL and full commit ID")
    plan = []
    series = lines(directory / "series")
    existing = {patch.name for patch in directory.glob("*.patch")}
    if len(set(series)) != len(series) or set(series) != existing:
        raise ValueError(f"{name}: series must list each patch exactly once")
    for entry in series:
        if not PATCH.fullmatch(entry):
            raise ValueError(f"{name}: invalid patch name: {entry}")
        path = directory / entry
        if path.is_symlink():
            raise ValueError(f"{name}: symlink in patch series: {entry}")
        plan.append({"name": entry, "sha256": hashlib.sha256(path.read_bytes()).hexdigest()})
    options = directory / "meson.options"
    flags = lines(options) if options.is_file() else []
    for flag in flags:
        if not re.fullmatch(r"-D[a-zA-Z_][a-zA-Z0-9_-]*=[a-zA-Z0-9_.-]+", flag):
            raise ValueError(f"{name}: invalid Meson option: {flag}")
    return {"name": name, "upstream": url, "commit": commit, "patches": plan,
            "meson_options": flags, "directory": directory}


def targets(name):
    if not NAME.fullmatch(name):
        raise ValueError("invalid component name")
    root = ROOT / name
    deps = root / "deps"
    private = sorted(deps.iterdir()) if deps.is_dir() else []
    for child in private:
        if not NAME.fullmatch(child.name) or not child.is_dir() or child.is_symlink():
            raise ValueError(f"invalid private dependency: {child.name}")
    result = [component(child.name, child) for child in private]
    if name in [item["name"] for item in result]:
        raise ValueError(f"{name}: dependency has the same name as the application")
    return [*result, component(name, root)]


def run(*args, env=None, cwd=None, capture=False):
    result = subprocess.run(args, check=True, text=True, cwd=cwd, env=env,
                            stdout=subprocess.PIPE if capture else None)
    return result.stdout.strip() if capture else None


def git(directory, *args, capture=False):
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0")
    return run("git", "-C", directory, "-c", "core.hooksPath=/dev/null",
               "-c", "user.name=quartz patches",
               "-c", "user.email=patches@quartz.invalid", *args,
               env=env, capture=capture)


def sources(arguments, recipes):
    overrides = {}
    names = {recipe["name"] for recipe in recipes}
    for argument in arguments:
        name, separator, path = argument.partition("=")
        if not separator or not path or name not in names or name in overrides:
            raise ValueError(f"invalid source override: {argument}")
        overrides[name] = str(Path(path).resolve(strict=True))
    return overrides


def recipe_record(recipe):
    return {key: value for key, value in recipe.items() if key != "directory"}


def prepare(work, recipes, overrides):
    if work.exists() or work.is_symlink():
        raise ValueError(f"work directory already exists: {work}")
    work.parent.mkdir(parents=True, exist_ok=True)
    # A failed fetch or conflicting patch leaves no partially published checkout.
    with tempfile.TemporaryDirectory(prefix=".patchctl-", dir=work.parent) as scratch:
        staging = Path(scratch) / "work"
        staging.mkdir()
        receipt = {}
        for recipe in recipes:
            name = recipe["name"]
            checkout = staging / "sources" / name
            checkout.mkdir(parents=True)
            git(checkout, "init", "--quiet")
            git(checkout, "remote", "add", "upstream", recipe["upstream"])
            git(checkout, "fetch", "--quiet", "--no-tags", "--depth=1", "--",
                overrides.get(name, recipe["upstream"]), recipe["commit"])
            git(checkout, "checkout", "--quiet", "--detach", recipe["commit"])
            for patch in recipe["patches"]:
                git(checkout, "am", "--no-gpg-sign", "--", recipe["directory"] / patch["name"])
            receipt[name] = dict(recipe_record(recipe),
                                 head=git(checkout, "rev-parse", "HEAD", capture=True))
        (staging / "prepared.json").write_text(json.dumps(receipt, indent=2) + "\n")
        if work.exists() or work.is_symlink():
            raise ValueError(f"work directory appeared during preparation: {work}")
        staging.rename(work)


def verify(work, recipes):
    receipt = json.loads((work / "prepared.json").read_text())
    for recipe in recipes:
        name = recipe["name"]
        checkout = work / "sources" / name
        record = receipt[name]
        head = git(checkout, "rev-parse", "HEAD", capture=True)
        changes = git(checkout, "status", "--porcelain", capture=True).splitlines()
        # Meson may leave this untracked lock after materializing a pinned wrap.
        changed = any(line != "?? subprojects/.wraplock" for line in changes)
        if record != dict(recipe_record(recipe), head=head) or changed:
            raise ValueError(f"{name}: pinned inputs or prepared checkout changed")
    return receipt


def build(work, recipes, jobs):
    receipt = verify(work, recipes)
    built = work / "built.json"
    built.unlink(missing_ok=True)
    for recipe in recipes:
        name = recipe["name"]
        source = work / "sources" / name
        output = work / "build" / name
        configure = ["meson", "setup", "--prefix=/usr", "--wrap-mode=nofallback"]
        if (output / "build.ninja").is_file():
            configure.append("--reconfigure")
        run(*configure, output, source, *recipe["meson_options"])
        run("meson", "compile", "-C", output, "-j", str(jobs))
        if recipe is not recipes[-1]:
            env = dict(os.environ, DESTDIR=str(work / "private"))
            run("meson", "install", "--no-rebuild", "-C", output, env=env)
    built.write_text(json.dumps(receipt, indent=2) + "\n")


def package(work, recipes, gem, destination):
    receipt = verify(work, recipes)
    if json.loads((work / "built.json").read_text()) != receipt:
        raise ValueError("build the verified source before packaging")
    name = recipes[-1]["name"]
    root = recipes[-1]["directory"]
    private = work / "private" / "usr"
    runtime = [str(private / "lib/x86_64-linux-gnu"), str(private / "lib64"),
               str(private / "lib")]
    if os.environ.get("LD_LIBRARY_PATH"):
        runtime.append(os.environ["LD_LIBRARY_PATH"])
    env = dict(os.environ, LD_LIBRARY_PATH=":".join(runtime))
    run(gem, "build", root, destination, "--", "sh", "stage.sh",
        work / "build" / name, work / "sources" / name, env=env)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    for command in ("plan", "prepare", "verify", "build", "package"):
        sub = commands.add_parser(command)
        sub.add_argument("component")
        if command != "plan":
            sub.add_argument("work", type=Path)
        if command == "prepare":
            sub.add_argument("--source", action="append", default=[], metavar="NAME=CHECKOUT")
        if command == "build":
            sub.add_argument("--jobs", type=int, default=4)
        if command == "package":
            sub.add_argument("gem", type=Path)
            sub.add_argument("destination", type=Path)
    adapter = commands.add_parser("stage-adapter")
    adapter.add_argument("component", choices=["gnome-gem"])
    adapter.add_argument("destination", type=Path)
    adapter.add_argument("--prefix", default="/usr")
    args = parser.parse_args()
    if args.command == "stage-adapter":
        destination = args.destination.resolve()
        if not os.path.isabs(args.prefix):
            raise ValueError("adapter prefix must be absolute")
        run("make", "-C", ROOT / args.component, "install",
            f"DESTDIR={destination}", f"PREFIX={args.prefix}")
        return
    recipes = targets(args.component)
    if args.command == "plan":
        print(json.dumps([recipe_record(recipe) for recipe in recipes], indent=2))
        return
    work = args.work.absolute()
    if args.command == "prepare":
        prepare(work, recipes, sources(args.source, recipes))
    elif args.command == "verify":
        for name, source in verify(work, recipes).items():
            print(f"{name}: {source['head']}")
    elif args.command == "build":
        if args.jobs < 1:
            raise ValueError("jobs must be positive")
        build(work, recipes, args.jobs)
    else:
        package(work, recipes, args.gem.resolve(strict=True), args.destination.absolute())


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        sys.exit(f"patchctl: {shlex.join(map(str, error.cmd))} failed"
                 if isinstance(error, subprocess.CalledProcessError) else f"patchctl: {error}")
