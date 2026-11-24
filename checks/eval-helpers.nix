# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/eval-helpers.nix
#
# Shared evaluation machinery for every check group below: plain functions with
# explicitly passed arguments (never `_module.args`). Moved here verbatim from
# ./default.nix. The `nixosBuildFails*` family and `evalSm`/`smBuildFails` live here
# (rather than in the group that uses them most) because two groups share the former
# and the assertions they guard are what the groups exist to run.

{
  lib,
  nixpkgs,
  system,
  posixModule,
  nixiamModules,
  systemManagerLib,
  bareStubs,
}:

let
  check = name: ok: detail: {
    inherit name ok detail;
  };

  evalNixosModules =
    modules:
    (import (nixpkgs + "/nixos/lib/eval-config.nix") {
      inherit system modules;
    }).config;

  sorted = lib.sort (a: b: a < b);
  serviceNames = cfg: sorted (lib.attrNames cfg.systemd.services);
  packageNames = cfg: sorted (map (p: p.name) cfg.environment.systemPackages);

  # NixOS enforces assertions when `system.build.toplevel` is forced, not on a bare read of
  # `config.assertions` (a passive list).
  nixosBuildFails =
    extraConfig:
    !(builtins.tryEval (
      builtins.seq
        (evalNixosModules [
          posixModule
          bareStubs
          extraConfig
        ]).system.build.toplevel.drvPath
        true
    )).success;

  nixosBuildFailsPackages =
    extraConfig:
    !(builtins.tryEval (
      builtins.seq
        (evalNixosModules [
          nixiamModules.packages
          bareStubs
          extraConfig
        ]).system.build.toplevel.drvPath
        true
    )).success;

  nixosAppliedBuildFails =
    extraConfig:
    !(builtins.tryEval (
      builtins.seq
        (evalNixosModules [
          posixModule
          nixiamModules."posix-applied"
          bareStubs
          extraConfig
        ]).system.build.toplevel.drvPath
        true
    )).success;

  # system-manager's makeSystemConfig gates its entire return value on assertions passing, so a
  # bare `.config` access already throws when one fails.
  evalSm =
    extraConfig:
    (systemManagerLib.makeSystemConfig {
      modules = [
        posixModule
        extraConfig
        { nixpkgs.hostPlatform = system; }
      ];
    }).config;

  smBuildFails = extraConfig: !(builtins.tryEval (builtins.seq (evalSm extraConfig) true)).success;
in
{
  inherit
    check
    evalNixosModules
    sorted
    serviceNames
    packageNames
    nixosBuildFails
    nixosBuildFailsPackages
    nixosAppliedBuildFails
    evalSm
    smBuildFails
    ;
}
