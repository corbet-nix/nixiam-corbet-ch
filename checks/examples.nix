# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/examples.nix
#
# Group 5: the shipped posix-registry example evaluates on its own -- internally
# consistent by construction. Moved here verbatim from ./default.nix.

{
  lib,
  system,
  posixModule,
  helpers,
}:

let
  inherit (helpers) check;

  examplePosixRegistry = lib.nixosSystem {
    inherit system;
    modules = [
      posixModule
      ../examples/posix-registry/configuration.nix
    ];
  };
in
{
  exampleResults = [
    (check "example/posix-registry-evaluates"
      (builtins.tryEval (builtins.seq examplePosixRegistry.config.system.build.toplevel.drvPath true)).success
      "the shipped example (examples/posix-registry) failed to evaluate -- it is meant to be internally consistent by construction"
    )
  ];
}
