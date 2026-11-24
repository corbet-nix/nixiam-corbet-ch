# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/lldap-reconcile.nix
#
# Group 7: lldap-reconcile -- the one assertion this module carries (credentialFile must
# never resolve inside the Nix store), in both directions. Moved here verbatim from
# ./default.nix.

{
  helpers,
  fixtures,
  lldapReconcileModule,
}:

let
  inherit (helpers) check evalNixosModules;
  inherit (fixtures) bareStubs lldapReconcileStorePath lldapReconcileRuntimePath;

  nixosBuildFailsLldapReconcileAlone =
    extraConfig:
    !(builtins.tryEval (
      builtins.seq
        (evalNixosModules [
          lldapReconcileModule
          bareStubs
          extraConfig
        ]).system.build.toplevel.drvPath
        true
    )).success;
in
{
  lldapReconcileResults = [
    (check "lldap-reconcile/disabled-builds-fine" (
      !(nixosBuildFailsLldapReconcileAlone { })
    ) "a host that never enables nixiam.lldapReconcile must never fail the build")

    (check "lldap-reconcile/credentialFile-inside-nix-store-fails-the-build"
      (nixosBuildFailsLldapReconcileAlone lldapReconcileStorePath)
      "expected nixiam.lldapReconcile.credentialFile pointing inside /nix/store to fail the build, but it succeeded -- this is the one assertion standing between an admin credential and a world-readable location"
    )

    (check "lldap-reconcile/credentialFile-outside-nix-store-builds-fine"
      (!(nixosBuildFailsLldapReconcileAlone lldapReconcileRuntimePath))
      "a credentialFile pointing at a plausible runtime secret path (outside /nix/store) must build fine"
    )
  ];
}
