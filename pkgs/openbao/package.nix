# SPDX-License-Identifier: MIT OR Apache-2.0
# pkgs/openbao/package.nix
#
# The OpenBao server (the Vault fork) at a release newer than nixpkgs carries, with its web UI.
# Adapted from NixOS/nixpkgs e7439b6b14ad3cc35d05608ebca9bce01a25f5f8,
# pkgs/by-name/op/openbao/package.nix (MIT). Retire this local pin when the root
# nixpkgs package supplies this security release or a newer reviewed release.
#
# Bump: change `version` and the three hashes together (`hash` of the source,
# `vendorHash`, and the UI's `pnpmDeps` hash in ./ui.nix; build once with
# `lib.fakeHash` to read each).
{
  lib,
  fetchFromGitHub,
  buildGo127Module,
  installShellFiles,
  versionCheckHook,
  callPackage,
}:
buildGo127Module (finalAttrs: {
  pname = "openbao";
  version = "2.7.1";

  src = fetchFromGitHub {
    owner = "openbao";
    repo = "openbao";
    tag = "v${finalAttrs.version}";
    hash = "sha256-SPmFX4gApN49399Yi8r+1TEJS8i9GD2KGy621axRNPk=";
  };
  vendorHash = "sha256-cm5NiwDX8TgH77vDLea37eRJi5CAIVQGspy65uCq24U=";
  proxyVendor = true;
  subPackages = [ "." ];
  tags = [ "ui" ];
  ldflags = [
    "-s"
    "-X github.com/openbao/openbao/v2/internal/version.GitCommit=${finalAttrs.src.rev}"
    "-X github.com/openbao/openbao/v2/internal/version.fullVersion=${finalAttrs.version}"
    "-X github.com/openbao/openbao/v2/internal/version.CommitDate=1970-01-01T00:00:00Z"
  ];
  postConfigure = ''
    cp -r --no-preserve=mode ${finalAttrs.passthru.ui} internal/http/web_ui
  '';
  nativeBuildInputs = [ installShellFiles ];
  postInstall = ''
    mv $out/bin/openbao $out/bin/bao
    installShellCompletion --bash --name bao <(echo complete -C "$out/bin/bao" bao)
  '';
  nativeInstallCheckInputs = [ versionCheckHook ];
  versionCheckProgram = "${placeholder "out"}/bin/bao";
  doInstallCheck = true;

  # Explicitly pass this package: the root pkgs.openbao is older than this pin.
  passthru.ui = callPackage ./ui.nix { openbao = finalAttrs.finalPackage; };
  meta = {
    homepage = "https://www.openbao.org/";
    description = "Open source, community-driven fork of Vault managed by the Linux Foundation";
    changelog = "https://github.com/openbao/openbao/blob/v${finalAttrs.version}/CHANGELOG.md";
    license = lib.licenses.mpl20;
    mainProgram = "bao";
  };
})
