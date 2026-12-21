# SPDX-License-Identifier: MIT OR Apache-2.0
# modules/authorized-keys.arch.nix
#
# Arch / system-manager backend for nixiam.authorizedKeys: creates or truncates
# ~/.ssh/authorized_keys files via systemd-tmpfiles f+ rules on every boot
# and activation, converging SSH access declaratively for non-NixOS backends.
{ config, lib, ... }:
let
  cfg = config.nixiam.authorizedKeys;
in
{
  options.nixiam.authorizedKeys = {
    enable = lib.mkEnableOption "declarative SSH authorized_keys convergence via systemd-tmpfiles f+ rules";

    users = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule (
          { name, ... }: {
            options = {
              home = lib.mkOption {
                type = lib.types.strMatching "^/.*";
                description = "Absolute home directory path for the user";
              };

              group = lib.mkOption {
                type = lib.types.str;
                default = name;
                description = "Owning group for the authorized_keys file";
              };

              mode = lib.mkOption {
                type = lib.types.strMatching "^[0-7]{4}$";
                default = "0600";
                description = "File mode for the authorized_keys file";
              };

              keys = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [ ];
                description = "Full authorized_keys lines (public keys only), deduplicated";
              };
            };
          }
        )
      );
      default = { };
      description = "Per-user authorized_keys configuration";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = lib.concatMap (
      name:
      let
        u = cfg.users.${name};
      in
      [
        {
          assertion = u.keys != [ ];
          message = "nixiam.authorizedKeys.users.${name}.keys must not be empty (an empty f+ rule would lock out SSH logins)";
        }
        {
          assertion = lib.all (
            k: lib.trim k != "" && !(lib.hasInfix "\n" k) && !(lib.hasInfix "\r" k)
          ) u.keys;
          message = "nixiam.authorizedKeys.users.${name}.keys entries must be non-empty single lines without newline or carriage-return characters";
        }
        {
          assertion =
            !(lib.hasInfix " " u.home) && !(lib.hasInfix "\t" u.home) && !(lib.hasInfix "\n" u.home);
          message = "nixiam.authorizedKeys.users.${name}.home must not contain whitespace";
        }
      ]
    ) (lib.attrNames cfg.users);

    systemd.tmpfiles.rules = lib.mkIf (cfg.users != { }) (
      let
        mkRule =
          name: u:
          let
            homeClean = lib.removeSuffix "/" u.home;
            keysLine = lib.concatStringsSep "\\n" (lib.unique u.keys);
          in
          "f+ ${homeClean}/.ssh/authorized_keys ${u.mode} ${name} ${u.group} - ${keysLine}";
      in
      lib.map (name: mkRule name cfg.users.${name}) (lib.attrNames cfg.users)
    );
  };
}
