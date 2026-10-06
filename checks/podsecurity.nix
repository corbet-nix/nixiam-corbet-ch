# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/podsecurity.nix
#
# Group 3: podSecurity -- the generated product itself, not just its type. Moved here
# verbatim from ./default.nix.

{
  lib,
  helpers,
  fixtures,
  posixModule,
}:

let
  inherit (helpers) check evalNixosModules;
  inherit (fixtures) bareStubs validRegistry;

  podSecCfg =
    (evalNixosModules [
      posixModule
      bareStubs
      validRegistry
    ]).nixiam.posix.podSecurity;
in
{
  podSecurityResults = [
    (check "podSecurity/native-pins-runAsUser-and-drops-all-capabilities" (
      podSecCfg.example-app.pod.runAsUser == 3000
      && podSecCfg.example-app.container.capabilities.drop == [ "ALL" ]
    ) "got: ${builtins.toJSON podSecCfg.example-app}")

    (check "podSecurity/puid-sets-env-and-never-pins-runAsUser" (
      !(podSecCfg.example-linuxserver-app.pod ? runAsUser)
      && podSecCfg.example-linuxserver-app.env.PUID == "3001"
      && podSecCfg.example-linuxserver-app.env.PGID == "3001"
    ) "got: ${builtins.toJSON podSecCfg.example-linuxserver-app}")
  ];
}
