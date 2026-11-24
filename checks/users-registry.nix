# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/users-registry.nix
#
# Group 6: users-registry -- modules/users.nix's own assertions, in both directions plus
# the silent-when-unimported case. The one asymmetry that makes users.nix's own
# posixIdentity reference DIFFERENT from posix.nix's uid-collision assertions: it must
# additionally stay SILENT when nixiam.posix is not imported into the composed system at
# all, proven by evaluating usersModule genuinely alone, never alongside posixModule,
# for that one fixture. Moved here verbatim from ./default.nix.

{
  lib,
  system,
  helpers,
  fixtures,
  posixModule,
  usersModule,
}:

let
  inherit (helpers) check evalNixosModules;
  inherit (fixtures)
    bareStubs
    validUsersWithPosix
    danglingPosixIdentity
    unresolvedPosixIdentityNoPosixModule
    contradictoryRemoval
    ;

  exampleUsersRegistry = lib.nixosSystem {
    inherit system;
    modules = [
      posixModule
      usersModule
      ../examples/users-registry/configuration.nix
    ];
  };

  # `nixosBuildFails` above always composes `[ posixModule bareStubs extraConfig ]` -- it does NOT
  # include `usersModule`, so it cannot be reused here as-is: a fixture setting `nixiam.users.*`
  # against a system that never imported `nixiam.nixosModules.users` fails for the WRONG reason
  # (an undeclared option), not the one this group means to test. Two more small helpers, each
  # composing the exact module list its own fixtures need.
  nixosBuildFailsUsersWithPosix =
    extraConfig:
    !(builtins.tryEval (
      builtins.seq
        (evalNixosModules [
          posixModule
          usersModule
          bareStubs
          extraConfig
        ]).system.build.toplevel.drvPath
        true
    )).success;

  nixosBuildFailsUsersAlone =
    extraConfig:
    !(builtins.tryEval (
      builtins.seq
        (evalNixosModules [
          usersModule
          bareStubs
          extraConfig
        ]).system.build.toplevel.drvPath
        true
    )).success;
in
{
  usersRegistryResults = [
    (check "users-registry/disabled-registry-builds-fine" (
      !(nixosBuildFailsUsersAlone { })
    ) "a host that declares no nixiam.users at all must never fail the build")

    (check "users-registry/valid-posixIdentity-reference-builds-fine" (
      !(nixosBuildFailsUsersWithPosix validUsersWithPosix)
    ) "a user whose posixIdentity names a real nixiam.posix.identities entry must build fine")

    (check "users-registry/dangling-posixIdentity-fails-the-build"
      (nixosBuildFailsUsersWithPosix danglingPosixIdentity)
      "expected a user's posixIdentity naming an ABSENT nixiam.posix.identities entry (with nixiam.posix imported and populated) to fail the build, but it succeeded"
    )

    (check "users-registry/unresolved-posixIdentity-is-silent-when-posix-module-is-not-imported"
      (!(nixosBuildFailsUsersAlone unresolvedPosixIdentityNoPosixModule))
      "the IDENTICAL unresolved posixIdentity reference as the dangling-reference fixture above, but composed WITHOUT nixiam.posix imported at all, must build fine -- this is what makes nixiam.users adoptable before nixiam.posix is, and it failed"
    )

    (check "users-registry/contradictory-enable-and-acknowledgeRemoval-fails-the-build"
      (nixosBuildFailsUsersAlone contradictoryRemoval)
      "expected a user declaring BOTH enable = true and a set acknowledgeRemoval to fail the build (the two disagree about whether this person should exist), but it succeeded"
    )

    (check "users-registry/example-evaluates"
      (builtins.tryEval (builtins.seq exampleUsersRegistry.config.system.build.toplevel.drvPath true)).success
      "the shipped example (examples/users-registry) failed to evaluate -- it is meant to be internally consistent by construction"
    )
  ];
}
