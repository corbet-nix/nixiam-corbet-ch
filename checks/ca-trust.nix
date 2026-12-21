# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/ca-trust.nix
#
# Eval-time tests for nixiam.caTrust across NixOS and system-manager backends.
{
  lib,
  helpers,
  fixtures,
  nixiamModules,
  systemManagerModules,
  systemManagerLib,
  system,
}:

let
  check = helpers.check;
  bareStubs = fixtures.bareStubs;

  # Synthetic placeholder path for builtins.pathExists checks (never a real CA
  # cert): an existing file in the repo root, relative to this checks directory.
  validFile = ../LICENSE-MIT;
  missingFile = ../nonexistent-example-ca.pem;

  # NixOS: compose the ca-trust NixOS module explicitly. `helpers.nixosBuildFails`
  # composes only posixModule, so it cannot exercise these assertions.
  evalNixos =
    extra:
    helpers.evalNixosModules [
      nixiamModules."ca-trust"
      bareStubs
      extra
    ];
  nixosCaTrustBuildFails =
    extra:
    !(builtins.tryEval (builtins.seq (evalNixos extra).system.build.toplevel.drvPath true)).success;

  # system-manager: compose the ca-trust system-manager module explicitly.
  # `helpers.evalSm` composes only posixModule, and `bareStubs` sets NixOS-only
  # options, so neither is used here.
  evalSm =
    extra:
    (systemManagerLib.makeSystemConfig {
      modules = [
        systemManagerModules."ca-trust"
        extra
        { nixpkgs.hostPlatform = system; }
      ];
    }).config;
  smCaTrustBuildFails = extra: !(builtins.tryEval (builtins.seq (evalSm extra) true)).success;

  anchorPath = "ca-certificates/trust-source/anchors/example-ca-r1.crt";
in
{
  caTrustResults = [
    # 1. NixOS disabled is a no-op.
    (check "ca-trust/nixos-disabled-is-noop" (
      (evalNixos { nixiam.caTrust.enable = false; }).security.pki.certificateFiles == [ ]
    ) "nixiam.caTrust disabled: security.pki.certificateFiles empty")

    # 2. NixOS enabled adds the declared certificate file.
    (check "ca-trust/nixos-enabled-adds-certificate-files" (
      (evalNixos {
        nixiam.caTrust.enable = true;
        nixiam.caTrust.anchors = {
          "example-ca-r1" = validFile;
        };
      }).security.pki.certificateFiles == [ validFile ]
    ) "nixiam.caTrust enabled: security.pki.certificateFiles contains validFile")

    # 3. NixOS with a missing certificate file fails evaluation.
    (check "ca-trust/nixos-missing-file-fails" (nixosCaTrustBuildFails {
      nixiam.caTrust.enable = true;
      nixiam.caTrust.anchors = {
        "example-ca-r1" = missingFile;
      };
    }) "nixiam.caTrust with missing cert file fails NixOS evaluation")

    # 4. system-manager disabled is a no-op: no anchor entry, no unit.
    (
      let
        out = evalSm { nixiam.caTrust.enable = false; };
      in
      check "ca-trust/sm-disabled-is-noop" (
        !(builtins.hasAttr anchorPath out.environment.etc) && !(out.systemd.services ? "nixiam-ca-trust")
      ) "system-manager ca-trust disabled: no environment.etc anchor, no nixiam-ca-trust unit"
    )

    # 5. system-manager enabled installs the anchor and the update-ca-trust unit,
    #    with restartTriggers watching both the anchor file and the anchor list.
    (
      let
        out = evalSm {
          nixiam.caTrust.enable = true;
          nixiam.caTrust.anchors = {
            "example-ca-r1" = validFile;
          };
        };
        unit = out.systemd.services.nixiam-ca-trust;
        triggers = unit.restartTriggers;
      in
      check "ca-trust/sm-enabled-installs-anchor-and-unit"
        (
          builtins.hasAttr anchorPath out.environment.etc
          && out.environment.etc.${anchorPath}.source == validFile
          && unit.serviceConfig.ExecStart == "/usr/bin/env PATH=/usr/bin:/usr/sbin /usr/bin/update-ca-trust"
          && builtins.elem (builtins.toString validFile) (map builtins.toString triggers)
          && builtins.elem (builtins.toJSON [ anchorPath ]) triggers
        )
        "system-manager ca-trust enabled: anchor installed, update-ca-trust unit defined, restartTriggers watch anchor file and anchor list"
    )

    # 6. system-manager with a missing certificate file fails evaluation.
    (check "ca-trust/sm-missing-file-fails" (smCaTrustBuildFails {
      nixiam.caTrust.enable = true;
      nixiam.caTrust.anchors = {
        "example-ca-r1" = missingFile;
      };
    }) "system-manager ca-trust with missing cert file fails makeSystemConfig evaluation")

    # 7. An invalid anchor name fails on both backends.
    (
      let
        cfg = {
          nixiam.caTrust.enable = true;
          nixiam.caTrust.anchors = {
            "../escape" = validFile;
          };
        };
      in
      check "ca-trust/invalid-anchor-name-fails-on-both" (
        nixosCaTrustBuildFails cfg && smCaTrustBuildFails cfg
      ) "nixiam.caTrust with invalid anchor name fails both NixOS and system-manager evaluations"
    )
  ];
}
