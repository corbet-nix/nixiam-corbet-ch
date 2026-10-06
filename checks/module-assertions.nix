# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/module-assertions.nix
#
# Group 2: module assertions, through a real NixOS evaluation -- every assertion
# modules/posix.nix (and the packages baseline) makes, in both directions. Moved here
# verbatim from ./default.nix.

{
  lib,
  helpers,
  fixtures,
  posixModule,
  nixiamModules,
}:

let
  inherit (helpers)
    check
    evalNixosModules
    nixosBuildFails
    nixosBuildFailsPackages
    nixosAppliedBuildFails
    ;
  inherit (fixtures)
    validRegistry
    domainUnset
    uidCollision
    gidCollision
    encounteredGroup
    chosenGroupOutsidePrivateBand
    encounteredGroupCollision
    encounteredAppliedGroup
    mismatchedEncounteredAppliedGroup
    baselineWithMissingPackage
    baselineWithThrowingPackage
    ;

  encounteredGroupCfg =
    (evalNixosModules [
      posixModule
      fixtures.bareStubs
      encounteredGroup
    ]).nixiam.posix;

  moduleResults = [
    (check "module/disabled-registry-builds-fine" (
      !(nixosBuildFails { })
    ) "a host that never enables nixiam.posix must never fail the build")

    (check "module/valid-enabled-registry-builds-fine" (
      !(nixosBuildFails validRegistry)
    ) "a valid, fully-populated registry must never fail the build")

    (check "module/missing-domain-fails-the-build" (nixosBuildFails domainUnset)
      "expected nixiam.posix.enable = true with domain unset to fail the build, but it succeeded"
    )

    (check "module/uid-collision-fails-the-build" (nixosBuildFails uidCollision)
      "expected two identities sharing a uid to fail the build, but it succeeded"
    )

    (check "module/gid-collision-fails-the-build" (nixosBuildFails gidCollision)
      "expected two identities resolving to the same gid after UPG resolution to fail the build, but it succeeded"
    )

    (check "module/encountered-group-outside-private-band-builds" (
      !(nixosBuildFails encounteredGroup)
    ) "a reason-bearing externally fixed group must be allowed outside the private band")

    (check "module/chosen-group-outside-private-band-fails"
      (nixosBuildFails chosenGroupOutsidePrivateBand)
      "a group without an encountered reason must remain inside the private band"
    )

    (check "module/encountered-group-still-participates-in-gid-collisions"
      (nixosBuildFails encounteredGroupCollision)
      "an encountered group must not bypass cross-table gid collision detection"
    )

    (check "module/encountered-group-projects-through-allGroups" (
      encounteredGroupCfg.allGroups.users == 100
    ) "allGroups must project a structured encountered group back to its numeric gid")

    (check "module/posix-applied-accepts-matching-encountered-group" (
      !(nixosAppliedBuildFails encounteredAppliedGroup)
    ) "posix-applied must compare the structured group's gid with the real host group")

    (check "module/posix-applied-rejects-mismatched-encountered-group"
      (nixosAppliedBuildFails mismatchedEncounteredAppliedGroup)
      "posix-applied must reject a host group whose gid differs from the structured registry entry"
    )
  ];

  # The baseline as the modules actually publish it, mapped for each backend.
  packagesCfg =
    (evalNixosModules [
      nixiamModules.packages
      fixtures.bareStubs
    ]).nixiam.packages;

  packageResults = [
    (check "packages/default-baseline-builds-on-nixos" (
      !(nixosBuildFailsPackages { })
    ) "nixiam packages baseline must resolve on NixOS without failing the build")

    (check "packages/unresolvable-entry-fails-on-nixos"
      (nixosBuildFailsPackages baselineWithMissingPackage)
      "a baseline override that names a non-existent nixpkgs package must fail on NixOS"
    )

    # Teeth for `forceable`: with existence as the only test, this fixture's package passes the
    # filter, reaches environment.systemPackages, and the build fails on nixpkgs' own message
    # instead of the module's assertion -- or does not fail here at all, because forcing
    # system.build.toplevel to weak head normal form never forces the package list.
    (check "packages/present-but-throwing-entry-fails-on-nixos"
      (nixosBuildFailsPackages baselineWithThrowingPackage)
      "a baseline override naming a package that EXISTS in nixpkgs but throws when forced (a throw-aliased rename, or one held back by an insecure dependency) must fail on NixOS -- presence alone is not resolution"
    )

    # The name map itself, independent of any nixpkgs: pacman kept `bitwarden` while nixpkgs
    # renamed its attribute to `bitwarden-desktop`, so the two planes must be handed different
    # strings from the one baseline entry.
    (check "packages/baseline-maps-bitwarden-per-backend"
      (
        builtins.elem "bitwarden-desktop" packagesCfg.nixosPackages
        && !(builtins.elem "bitwarden" packagesCfg.nixosPackages)
        && builtins.elem "bitwarden" packagesCfg.archPackages
      )
      "the one baseline entry `bitwarden` must reach NixOS as `bitwarden-desktop` and pacman as `bitwarden` -- got nixosPackages: ${builtins.toJSON packagesCfg.nixosPackages}, archPackages: ${builtins.toJSON packagesCfg.archPackages}"
    )
  ];
in
{
  inherit moduleResults packageResults;
}
