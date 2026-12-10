# SPDX-License-Identifier: MIT OR Apache-2.0
# pkgs/openbao/ui.nix
#
# The OpenBao web UI, built from the same source as ./package.nix.
# From NixOS/nixpkgs e7439b6b14ad3cc35d05608ebca9bce01a25f5f8,
# pkgs/by-name/op/openbao/ui.nix (MIT), using the explicitly supplied package.
{
  stdenvNoCC,
  openbao,
  fetchPnpmDeps,
  pnpmConfigHook,
  pnpmBuildHook,
  pnpm_10,
  nodejs-slim_22,
}:
let
  nodejs-slim = nodejs-slim_22;
  pnpm = pnpm_10.override { inherit nodejs-slim; };
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = openbao.pname + "-ui";
  inherit (openbao) version src;
  sourceRoot = "${finalAttrs.src.name}/ui";
  nativeBuildInputs = [
    pnpmConfigHook
    pnpmBuildHook
    pnpm
    nodejs-slim
  ];
  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs)
      pname
      version
      src
      sourceRoot
      ;
    inherit pnpm;
    fetcherVersion = 4;
    hash = "sha256-1xGtrzvB1mVh5kKxmANNcj9NJ7mIIEtKyvfunMuiiAM=";
  };
  postConfigure = ''
    substituteInPlace .ember-cli \
      --replace-fail "../internal/http/web_ui" "$out"
  '';
  dontInstall = true;
  meta = (builtins.removeAttrs openbao.meta [ "mainProgram" ]) // {
    description = openbao.meta.description + " - web UI";
  };
})
