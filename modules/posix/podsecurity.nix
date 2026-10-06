# SPDX-License-Identifier: MIT OR Apache-2.0
# modules/posix/podsecurity.nix
#
# `nixiam.posix.podSecurity`: the read-only generated Kubernetes securityContext per
# declared identity. Split out of modules/posix.nix -- see its header for the purity
# invariant and the fold-back history. Imported by it, never composed alone.
#
# NOTE: `resolvedGid` is duplicated here and in modules/posix.nix (which needs it for
# the cross-table gid-collision assertion). One line, deliberately copied rather than
# threaded through the module system, so each file stays self-contained.
{ config, lib, ... }:

with lib;

let
  cfg = config.nixiam.posix;

  # `null` gid resolves to the identity's own uid -- a User Private Group,
  # the common case and the only one that needs no explicit thought. See
  # `identities.<name>.gid`'s own description for the real failure mode
  # that makes the override exist at all.
  resolvedGid = ident: if ident.gid == null then ident.uid else ident.gid;

  mkPodSecurityFor =
    ident:
    if ident.variant == "puid" then
      {
        # No `runAsUser`/`runAsGroup`, and no `capabilities.drop` -- see
        # `variant`'s own description for why forcing either would break the
        # root-phase chown-then-drop sequence this variant exists to allow.
        pod = {
          fsGroup = resolvedGid ident;
        };
        container = {
          allowPrivilegeEscalation = false;
        };
        env = {
          PUID = toString ident.uid;
          PGID = toString (resolvedGid ident);
        };
      }
    else
      {
        pod = {
          runAsNonRoot = true;
          runAsUser = ident.uid;
          runAsGroup = resolvedGid ident;
          fsGroup = resolvedGid ident;
          seccompProfile.type = "RuntimeDefault";
        };
        container = {
          allowPrivilegeEscalation = false;
          readOnlyRootFilesystem = ident.roRootfs;
          capabilities = {
            drop = [ "ALL" ];
          }
          // optionalAttrs ident.netBind { add = [ "NET_BIND_SERVICE" ]; };
        };
        env = { };
      };
in
{
  options.nixiam.posix = {
    podSecurity = mkOption {
      type = types.attrsOf (
        types.submodule {
          options = {
            pod = mkOption {
              type = types.attrs;
              description = "Fields that belong on the Pod's own `spec.securityContext`.";
            };
            container = mkOption {
              type = types.attrs;
              description = "Fields that belong on this container's `securityContext` specifically.";
            };
            env = mkOption {
              type = types.attrsOf types.str;
              description = ''
                Extra environment variables this identity's variant needs
                (`PUID`/`PGID` for `"puid"`; empty for `"native"`, which
                needs no environment-level help to reach its uid at all).
              '';
            };
          };
        }
      );
      readOnly = true;
      default = mapAttrs (_: mkPodSecurityFor) cfg.identities;
      description = ''
        THE PRODUCT this module actually exists to generate: one
        Kubernetes securityContext per declared identity, split into
        `pod`/`container`/`env` to match how Kubernetes itself splits a
        securityContext across those three places. Read-only and entirely
        derived from `identities.<name>` -- there is no separate place to
        declare a pod's `runAsUser` by hand, and that absence is the whole
        point: a pod's securityContext is generated from the exact same
        declaration that determines the uid its data is actually chowned
        to elsewhere, so the two literally cannot say two different
        numbers. Consume it as
        `config.nixiam.posix.podSecurity.<name>.pod` /
        `.container` / `.env` from whatever module renders the actual
        Kubernetes manifest.
      '';
    };
  };
}
