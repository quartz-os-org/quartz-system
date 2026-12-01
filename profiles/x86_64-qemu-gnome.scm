;; The image digest pins the Fedora build container. The assembled image
;; records the resolved RPM versions separately.
'((target . x86_64-qemu)
  (desktop . gnome)
  (init . systemd)
  (build-image . "quay.io/fedora/fedora@sha256:79a29f94101a104e1710b8b512df2b31121d9b2fa3963f925e0a939fd9154800"))
