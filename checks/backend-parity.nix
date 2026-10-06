# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/backend-parity.nix
#
# Group 4: backend parity -- the same fixtures through system-manager's own eval
# instead of NixOS's. Moved here verbatim from ./default.nix.

{
  helpers,
  fixtures,
}:

let
  inherit (helpers) check nixosBuildFails smBuildFails;
  inherit (fixtures)
    validRegistry
    domainUnset
    uidCollision
    gidCollision
    encounteredGroup
    chosenGroupOutsidePrivateBand
    ;
in
{
  backendParityResults = [
    (check "backend-parity/valid-registry-builds-on-both" (
      !(nixosBuildFails validRegistry) && !(smBuildFails validRegistry)
    ) "a valid registry should never fail on either backend")

    (check "backend-parity/missing-domain-fails-on-both" (
      nixosBuildFails domainUnset && smBuildFails domainUnset
    ) "a missing domain should fail identically on both backends")

    (check "backend-parity/uid-collision-fails-on-both" (
      nixosBuildFails uidCollision && smBuildFails uidCollision
    ) "a uid collision should fail identically on both backends")

    (check "backend-parity/gid-collision-fails-on-both" (
      nixosBuildFails gidCollision && smBuildFails gidCollision
    ) "a gid collision should fail identically on both backends")

    (check "backend-parity/encountered-group-builds-on-both" (
      !(nixosBuildFails encounteredGroup) && !(smBuildFails encounteredGroup)
    ) "a reason-bearing encountered group should build identically on both backends")

    (check "backend-parity/chosen-out-of-band-group-fails-on-both" (
      nixosBuildFails chosenGroupOutsidePrivateBand && smBuildFails chosenGroupOutsidePrivateBand
    ) "a chosen out-of-band group should fail identically on both backends")
  ];
}
