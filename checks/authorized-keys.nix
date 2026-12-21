# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/authorized-keys.nix
#
# Eval-time tests for nixiam.authorizedKeys on system-manager/Arch backend.
{
  lib,
  helpers,
  systemManagerModules,
  systemManagerLib,
  system,
}:

let
  check = helpers.check;

  # Synthetic dummy public-key strings for testing (never real keys)
  testKey1 = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIExampleTestKey0000000000000000000000000001 alice@example";
  testKey2 = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIExampleTestKey0000000000000000000000000002 bob@example";

  # system-manager evaluation
  evalSm =
    extra:
    (systemManagerLib.makeSystemConfig {
      modules = [
        systemManagerModules."authorized-keys"
        extra
        { nixpkgs.hostPlatform = system; }
      ];
    }).config;

  smBuildFails = extra: !(builtins.tryEval (builtins.seq (evalSm extra) true)).success;

in
{
  authorizedKeysResults = [
    # 1. disabled-emits-no-rule: enable = false builds cleanly and adds no authorized_keys line
    (
      let
        out = evalSm { nixiam.authorizedKeys.enable = false; };
      in
      check "authorized-keys/disabled-emits-no-rule" (builtins.all
        (r: !lib.hasInfix ".ssh/authorized_keys" r)
        out.systemd.tmpfiles.rules
      ) "nixiam.authorizedKeys disabled: no .ssh/authorized_keys tmpfiles rule"
    )

    # 2. enabled-emits-f-plus-rule: enable = true emits correct f+ rule
    (
      let
        out = evalSm {
          nixiam.authorizedKeys.enable = true;
          nixiam.authorizedKeys.users = {
            example = {
              home = "/srv/example-user";
              keys = [
                testKey1
                testKey2
              ];
            };
          };
        };
        expected = "f+ /srv/example-user/.ssh/authorized_keys 0600 example example - ${testKey1}\\n${testKey2}";
      in
      check "authorized-keys/enabled-emits-f-plus-rule"
        (builtins.elem expected out.systemd.tmpfiles.rules)
        "nixiam.authorizedKeys enabled: correct f+ rule emitted for user with multiple keys"
    )

    # 3. deduplicates-keys: passing [ key1 key2 key1 ] emits only key1\nkey2
    (
      let
        out = evalSm {
          nixiam.authorizedKeys.enable = true;
          nixiam.authorizedKeys.users = {
            deduplicated = {
              home = "/var/empty/deduplicated";
              keys = [
                testKey1
                testKey2
                testKey1
              ];
            };
          };
        };
        expected = "f+ /var/empty/deduplicated/.ssh/authorized_keys 0600 deduplicated deduplicated - ${testKey1}\\n${testKey2}";
      in
      check "authorized-keys/deduplicates-keys" (builtins.elem expected out.systemd.tmpfiles.rules)
        "nixiam.authorizedKeys deduplicates keys: duplicate keys removed from output"
    )

    # 4. empty-keys-fails: enable = true with keys = [ ] fails evaluation
    (check "authorized-keys/empty-keys-fails" (smBuildFails {
      nixiam.authorizedKeys.enable = true;
      nixiam.authorizedKeys.users = {
        empty-user = {
          home = "/srv/empty-user";
          keys = [ ];
        };
      };
    }) "nixiam.authorizedKeys with empty keys list fails evaluation")

    # 5. embedded-newline-fails: key containing \n fails evaluation
    (check "authorized-keys/embedded-newline-fails" (smBuildFails {
      nixiam.authorizedKeys.enable = true;
      nixiam.authorizedKeys.users = {
        bad-keys = {
          home = "/srv/bad-keys";
          keys = [ "ssh-ed25519 AAAAB${testKey1}\nmalicious" ];
        };
      };
    }) "nixiam.authorizedKeys with embedded newline in key fails evaluation")

    # 6. relative-home-fails: home = "relative/path" fails evaluation
    (check "authorized-keys/relative-home-fails" (smBuildFails {
      nixiam.authorizedKeys.enable = true;
      nixiam.authorizedKeys.users = {
        relative-home = {
          home = "relative/path";
          keys = [ testKey1 ];
        };
      };
    }) "nixiam.authorizedKeys with relative home path fails evaluation")
  ];
}
