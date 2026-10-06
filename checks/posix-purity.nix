# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/posix-purity.nix
#
# Group 1: posix-purity. Proves modules/posix.nix (and every modules/posix/*.nix file
# it imports) is pure data: no `pkgs` argument, no `systemd.services` or
# `environment.systemPackages` text, and composing it alone changes neither systemd
# units nor packages vs. the identical bare system. The decoy module and the three
# meta-tests prove the mechanism itself has teeth. Moved here verbatim from
# ./default.nix.

{
  lib,
  pkgs,
  helpers,
  fixtures,
  posixModule,
}:

let
  inherit (helpers)
    check
    evalNixosModules
    serviceNames
    packageNames
    ;
  inherit (fixtures) bareStubs;

  isCommentLine = line: builtins.match "[ \t]*#.*" line != null;
  stripComments =
    src: lib.concatStringsSep "\n" (lib.filter (l: !(isCommentLine l)) (lib.splitString "\n" src));

  # `posix.nix` is a thin wrapper importing `modules/posix/*.nix` (one concept per file -- see
  # its own split-map comment), so both source-text halves of this proof must read every file,
  # not just the entrypoint: reading only the wrapper would let a `pkgs` argument or a
  # `systemd.services` write in any split file pass silently.
  posixSrcFiles = [
    ../modules/posix.nix
    ../modules/posix/identities.nix
    ../modules/posix/groups.nix
    ../modules/posix/podsecurity.nix
  ];

  posixSrc = stripComments (lib.concatMapStringsSep "\n" builtins.readFile posixSrcFiles);

  cfg-bare = evalNixosModules [ bareStubs ];
  cfg-posix-alone = evalNixosModules [
    posixModule
    ../examples/posix-registry/configuration.nix
  ];

  # A deliberately broken stand-in for posix.nix, used ONLY to prove (a)/(c)/(d) actually have
  # teeth -- never composed alongside the real modules/posix.nix, and never shipped as a module
  # this repo exports.
  brokenPosixModule =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      options.nixiamPosixDecoy.enable = lib.mkEnableOption "decoy, for the purity check's own meta-tests -- never a real nixiam.posix module";
      config = lib.mkIf config.nixiamPosixDecoy.enable {
        systemd.services.nixiam-posix-decoy-unit.script = "exit 0";
        environment.systemPackages = [ pkgs.hello ];
      };
    };

  cfg-broken-posix-alone = evalNixosModules [
    bareStubs
    brokenPosixModule
    { nixiamPosixDecoy.enable = true; }
  ];
in
{
  purityResults = [
    (check "posix-purity/no-pkgs-argument"
      (lib.all (f: !(lib.functionArgs (import f) ? pkgs)) posixSrcFiles)
      "modules/posix.nix (or one of the modules/posix/*.nix files it imports) now binds a `pkgs` argument -- the header's opening paragraph promises this never happens"
    )

    (check "posix-purity/source-never-mentions-systemd-services"
      (!(lib.hasInfix "systemd.services" posixSrc))
      "the posix module's source text (modules/posix.nix or one of the modules/posix/*.nix files it imports) now contains the literal string \"systemd.services\""
    )

    (check "posix-purity/source-never-mentions-environment-systemPackages"
      (!(lib.hasInfix "environment.systemPackages" posixSrc))
      "the posix module's source text (modules/posix.nix or one of the modules/posix/*.nix files it imports) now contains the literal string \"environment.systemPackages\""
    )

    (check "posix-purity/alone-adds-no-new-systemd-units"
      (serviceNames cfg-posix-alone == serviceNames cfg-bare)
      "composing nixosModules.posix alone changed systemd.services vs. the identical system without it -- got: ${builtins.toJSON (serviceNames cfg-posix-alone)}, expected: ${builtins.toJSON (serviceNames cfg-bare)}"
    )

    (check "posix-purity/alone-adds-no-new-packages"
      (packageNames cfg-posix-alone == packageNames cfg-bare)
      "composing nixosModules.posix alone changed environment.systemPackages vs. the identical system without it -- got: ${builtins.toJSON (packageNames cfg-posix-alone)}, expected: ${builtins.toJSON (packageNames cfg-bare)}"
    )

    (check "posix-purity/mechanism-catches-a-real-systemd-unit (meta-test)"
      (serviceNames cfg-broken-posix-alone != serviceNames cfg-bare)
      "a decoy module that DOES add a systemd unit was not caught by the systemd.services comparison -- the comparison itself, not posix.nix, is what's broken"
    )

    (check "posix-purity/mechanism-catches-a-real-package (meta-test)"
      (packageNames cfg-broken-posix-alone != packageNames cfg-bare)
      "a decoy module that DOES add environment.systemPackages was not caught by the package-name comparison -- the comparison itself, not posix.nix, is what's broken"
    )

    (check "posix-purity/functionArgs-mechanism-catches-a-pkgs-argument (meta-test)"
      (lib.functionArgs brokenPosixModule ? pkgs)
      "the decoy module (which binds `pkgs` in its own header) was not detected by functionArgs -- the mechanism itself is broken"
    )
  ];
}
