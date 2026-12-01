;; Assemble the isolated GNOME preview through its Scheme profile.
(use-modules (ice-9 match))

(match (command-line)
  ((script profile kernel output release password-file preload ...)
   (match (primitive-load (canonicalize-path profile))
     ((('target . 'x86_64-qemu)
       ('desktop . 'gnome)
       ('init . 'systemd)
       ('build-image . (? string? image)))
      (let* ((project (dirname (canonicalize-path script)))
             (assemble (string-append project "/board/gnome/assemble.sh")))
        (exit (if (zero? (apply system* "sh" assemble image kernel output release password-file preload))
                  0
                  1))))
     (_ (error "Expected the x86-64 QEMU GNOME and systemd profile"))))
  (_ (format (current-error-port)
             "Usage: guile deploy-gnome.scm PROFILE KERNEL OUTPUT RELEASE PASSWORD_FILE [GEM_CLI FILE.gem ...]~%")
     (exit 2)))
