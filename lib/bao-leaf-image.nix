# SPDX-License-Identifier: MIT OR Apache-2.0
# Minimal non-root OCI image for jobs that request or renew TLS leaf certificates
# from an OpenBao PKI mount: bash, curl, openssl, jq, coreutils, grep, awk, and
# CA roots, running as nobody (65534:65534) with a world-writable /tmp.
{
  pkgs,
  name ? "bao-leaf",
  tag ? "1",
}:
pkgs.dockerTools.buildLayeredImage {
  inherit name tag;
  contents = [
    pkgs.bashInteractive
    pkgs.coreutils
    pkgs.curl
    pkgs.openssl
    pkgs.jq
    pkgs.gnugrep
    pkgs.gawk
    pkgs.cacert
    pkgs.dockerTools.fakeNss
  ];
  extraCommands = "mkdir -m 1777 tmp";
  config = {
    Env = [
      "PATH=/bin"
      "SSL_CERT_FILE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"
    ];
    User = "65534:65534";
  };
}
