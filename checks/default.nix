# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/default.nix
#
# EVAL-TIME tests. No VM, no build beyond forcing evaluation: nothing here starts lldap, binds a
# port, performs an OIDC round trip, or runs any acting code at all -- posix.nix has none to run in
# the first place. The groups below prove different things about different modules:
#
#   `modules-evaluate` -- every module this flake exports (lldap, pocket-id, posix) composed into
#   one NixOS system from examples/host/configuration.nix, forcing every assertion each one makes.
#   `nixiamModules` is `self.nixosModules` in full, so posix rides along too, composed but disabled
#   (examples/host declares no `nixiam.posix`), which is itself the running proof that an unused
#   registry costs the identity-provider stack nothing. examples/host is deliberately NOT where
#   posix gets exercised for real -- see `eval-tests` below for that.
#
#   `eval-tests` -- eight check groups, one file per property group (PLAN §3): shared
#   fixtures in ./fixtures.nix, shared evaluation machinery in ./eval-helpers.nix,
#   then posix-purity, module assertions (+packages baseline), podSecurity,
#   backend-parity, shipped examples, users-registry, and lldap-reconcile. Groups take
#   their fixtures and function arguments explicitly (never `_module.args`); the decoy
#   module in posix-purity.nix exists only for the purity meta-tests, never as a
#   replacement for a real module. Nothing here starts lldap-reconcile's own
#   systemd unit or calls its script against anything -- that proof (idempotency; the
#   deletion-refusal behavior) is necessarily a runtime property of a shell script talking to a
#   real or mocked lldap, not something Nix evaluation alone can demonstrate; see
#   experiments/README.md for where that was actually exercised, against a local mock, never a
#   live lldap.
{
  pkgs,
  lib,
  nixpkgs,
  system,
  nixiamModules,
  systemManagerModules,
  posixModule,
  usersModule,
  lldapReconcileModule,
  systemManagerLib,
}:

let
  fixtures = import ./fixtures.nix { inherit lib; };

  helpers = import ./eval-helpers.nix {
    inherit
      lib
      nixpkgs
      system
      posixModule
      nixiamModules
      systemManagerLib
      ;
    inherit (fixtures) bareStubs;
  };

  purity = import ./posix-purity.nix {
    inherit
      lib
      pkgs
      helpers
      fixtures
      posixModule
      ;
  };

  moduleAssertions = import ./module-assertions.nix {
    inherit
      lib
      helpers
      fixtures
      posixModule
      nixiamModules
      ;
  };

  podsecurity = import ./podsecurity.nix {
    inherit
      lib
      helpers
      fixtures
      posixModule
      ;
  };

  backendParity = import ./backend-parity.nix {
    inherit helpers fixtures;
  };

  examples = import ./examples.nix {
    inherit
      lib
      system
      helpers
      posixModule
      ;
  };

  usersRegistry = import ./users-registry.nix {
    inherit
      lib
      system
      helpers
      fixtures
      posixModule
      usersModule
      ;
  };

  lldapReconcile = import ./lldap-reconcile.nix {
    inherit helpers fixtures lldapReconcileModule;
  };

  caTrust = import ./ca-trust.nix {
    inherit
      lib
      helpers
      fixtures
      nixiamModules
      systemManagerModules
      systemManagerLib
      system
      ;
  };

  authorizedKeys = import ./authorized-keys.nix {
    inherit
      lib
      helpers
      systemManagerModules
      systemManagerLib
      system
      ;
  };

  # ══ modules-evaluate: every exported module, composed from examples/host ═══════════════════════
  modules-evaluate =
    let
      host =
        (import (nixpkgs + "/nixos/lib/eval-config.nix") {
          inherit system;
          modules = lib.attrValues nixiamModules ++ [ ../examples/host/configuration.nix ];
        }).config;
    in
    # The string context around the derivation path MUST be discarded. A store path inside a
    # string is tracked as a build dependency, so keeping it would BUILD an entire NixOS system
    # rather than evaluate one -- minutes and a multi-gigabyte download versus seconds.
    pkgs.writeText "nixiam-host-drvpath" (
      builtins.unsafeDiscardStringContext host.system.build.toplevel.drvPath
    );

  results =
    purity.purityResults
    ++ moduleAssertions.moduleResults
    ++ moduleAssertions.packageResults
    ++ podsecurity.podSecurityResults
    ++ backendParity.backendParityResults
    ++ examples.exampleResults
    ++ usersRegistry.usersRegistryResults
    ++ lldapReconcile.lldapReconcileResults
    ++ caTrust.caTrustResults
    ++ authorizedKeys.authorizedKeysResults;

  failed = builtins.filter (r: !r.ok) results;
  report = lib.concatMapStringsSep "\n" (r: "  - ${r.name}: ${r.detail}") failed;

  eval-tests =
    if failed != [ ] then
      throw ''
        nixiam eval-tests FAILED (${toString (builtins.length failed)}/${toString (builtins.length results)}):
        ${report}
      ''
    else
      # Depending on `passedCount` forces `results`, so the tests genuinely run under
      # `nix flake check` rather than merely being defined.
      pkgs.runCommand "nixiam-eval-tests" { passedCount = toString (builtins.length results); } ''
        echo "all $passedCount nixiam eval tests passed"
        touch $out
      '';
in
{
  inherit modules-evaluate eval-tests;
  cert-expiry = import ./cert-expiry.nix { inherit pkgs lib; };
  bao-leaf-image = import ./bao-leaf-image.nix { inherit pkgs lib; };
}
