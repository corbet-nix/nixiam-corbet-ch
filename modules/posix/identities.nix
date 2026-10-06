# SPDX-License-Identifier: MIT OR Apache-2.0
# modules/posix/identities.nix
#
# `nixiam.posix.identities` (the per-identity uid/gid table) and
# `nixiam.posix.identityRange` (the band service-identity numbers must fall inside).
# Split out of modules/posix.nix -- see its header for the purity invariant, the
# fold-back history, and why the cross-table assertions stay there. Imported by it,
# never composed alone.
{ lib, ... }:

with lib;

let
  identitySubmodule = types.submodule {
    options = {
      uid = mkOption {
        type = types.int;
        description = ''
          The one authoritative uid for this identity. Required, with no
          default: inventing a "next free number" automatically is exactly
          how two identities end up on the same uid without either
          declaration looking wrong on its own -- see the uid-uniqueness
          assertion below for the concrete failure this is designed to
          make impossible instead of merely unlikely.

          Keep the actual allocation policy in the consuming deployment's
          private registry. Reserve a deliberate block, avoid platform-owned
          ranges, and never reuse a number after an identity is retired.
        '';
      };

      encountered = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "grafana's own image runs as 472 and chowns nothing at startup";
        description = ''
          Set this ONLY for an identity whose number was ENCOUNTERED rather than CHOSEN -- fixed by
          something outside this registry, so it is not ours to move -- and say in one sentence
          WHERE it comes from. Presence of a reason exempts this identity from `identityRange`;
          absence means the band applies.

          Two kinds qualify. An upstream image or on-disk format that baked the number in; and a
          system-wide convention that owns a range outright -- an LXC/LXD idmap base at 100000,
          which is what `/etc/subuid` allocates and what a container's whole remapped block is
          anchored to. The band is for single-process service identities we hand out; neither of
          those is one, and widening the band to swallow them would be worse than exempting them:
          a range stretched to 165536 silently admits systemd's own DynamicUser allocations
          (61184-65519), which is exactly the host-allocated accident this check exists to reject.

          The distinction is the one the `uid` option above already draws.
          An upstream image or existing on-disk format may fix a number that
          cannot be changed merely by declaring a different one here.

          A free-form STRING rather than a boolean, deliberately. `encountered = true;` is a flag
          anyone can copy onto the next identity to silence the check; a sentence naming the image
          or format that fixed the number is a claim someone can go verify, and it is the only
          thing distinguishing "upstream forces this" from "I did not want to migrate today".
        '';
      };

      gid = mkOption {
        type = types.nullOr types.int;
        default = null;
        example = 3007;
        description = ''
          Primary gid for this identity, or `null` (the default) for a
          User Private Group -- gid numerically equal to `uid`. Leave this
          at `null` unless you have a concrete, verified reason not to:
          UPG is simpler to reason about and is what every generated
          `podSecurity` entry assumes unless this is set.

          The override exists because some container images do NOT bake a
          UPG layout: the process's own uid and its actual primary group
          number are two different values inside that specific image (a
          backend process and the reverse proxy in front of it sharing one
          group so the proxy can read the backend's generated output, say,
          while the backend's own uid belongs to a different group
          entirely). Get this wrong -- leave it at the UPG default when the
          image's real group differs -- and the failure is silent on BOTH
          ends: the backend still starts, still writes its own files
          successfully (it owns them by uid, not by this group), and the
          sibling process that was supposed to read them via group
          membership just... doesn't, with a permission failure that
          points at neither value directly, discovered only once someone
          notices the sibling's read count is short.
        '';
      };

      variant = mkOption {
        type = types.enum [
          "native"
          "puid"
        ];
        default = "native";
        description = ''
          How this identity actually reaches its running uid, which is
          the one thing `podSecurity` below cannot infer from a bare
          number and genuinely needs to know:

          - `"native"` (default): the image's own entrypoint runs directly
            as the target non-root uid from the first instruction. The
            generated pod securityContext can and does pin `runAsUser`/
            `runAsGroup` directly -- Kubernetes itself refuses to start
            the container if the image tries to run as anything else.

          - `"puid"`: the linuxserver.io/s6-overlay family and anything
            built the same way -- the entrypoint starts AS ROOT, chowns
            its own config directory to match the identity, and only then
            drops privilege internally to the uid/gid it was told about
            via `PUID`/`PGID` environment variables. Setting `runAsUser`
            on a pod like this does not relax anything usefully -- the
            entrypoint's own root-required chown step is what fails
            instead, uselessly, in a different way. This variant tells
            `podSecurity` to supply `PUID`/`PGID` env vars instead, and to
            leave `runAsUser` unset entirely so the container is still
            allowed to start as root and perform its own drop. It also
            deliberately does NOT force `capabilities.drop = [ "ALL" ]`
            the way `"native"` does: an s6-style root-phase needs
            `CAP_CHOWN`/`CAP_SETUID`/`CAP_SETGID` to perform that drop at
            all, so stripping capabilities at the Kubernetes layer would
            break the exact mechanism this variant exists to support.
        '';
      };

      netBind = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Set when this identity needs to bind a privileged port (< 1024)
          while still running as a non-root uid -- its own resolver
          listening on 53, an ingress on 80/443 run without the ingress
          controller's usual root path, that kind of thing. Adds
          `CAP_NET_BIND_SERVICE` to the generated `"native"` securityContext
          instead of the much bigger hammer of just running as root; has
          no effect on a `"puid"` identity (see `variant` above for why
          that variant's container is never capability-stripped at all,
          which makes granting one specific capability back meaningless).
        '';
      };

      roRootfs = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Set `readOnlyRootFilesystem` on the generated `"native"`
          securityContext -- worth turning on for anything that has no
          business writing outside its declared data paths, since it turns
          a whole class of "wrote somewhere it shouldn't have" mistakes
          (a leaked temp file, a misconfigured cache path) into an
          immediate, visible failure instead of a silent write nobody
          notices until disk pressure or a security review finds it.
        '';
      };

      reconcile = mkOption {
        type = types.bool;
        default = true;
        description = ''
          Whether an ownership-reconciling automation elsewhere
          (the sibling module that actually walks dataset paths and
          calls `chown`/`chmod` -- see this module's header for why that
          logic does not and must not live here) is allowed to bring this
          identity's on-disk data into line with its declared uid/gid.

          `false` means: this identity is still declared here, so
          everything else can still reference its uid/gid
          and every assertion in this module still checks it for
          collisions -- but no automation may act on it, because something
          ELSE already owns that data's ownership lifecycle. Concretely,
          two real shapes this covers: a database whose own
          migration/init tooling manages its data directory's ownership as
          part of its own startup sequence (a reconciler racing it would
          be fighting a well-behaved process, not fixing a broken one),
          and a data path that is genuinely somebody else's -- a separate,
          already-running system that happens to share this registry's
          numbering scheme but keeps its own automation in charge of
          applying it. Get this backwards (leave it `true` for a path a
          reconciler must not touch) and the very next reconcile pass
          chowns data out from under whatever legitimately owns it.
        '';
      };
    };
  };
in
{
  options.nixiam.posix = {
    identities = mkOption {
      type = types.attrsOf identitySubmodule;
      default = { };
      description = ''
        The registry itself: one entry per app/service identity that
        needs a stable uid across every host, consumed by anything that
        needs to own filesystem paths as that uid (a dataset-shape module
        elsewhere) and by this module's own generated
        `podSecurity.<name>` (below) for anything that runs it as a
        Kubernetes pod. Declare an identity exactly once, here, and have
        every consumer reference `config.nixiam.posix.identities.<name>`
        (or the generated `podSecurity.<name>`) instead of repeating the
        literal uid -- that repetition, not this registry, is what lets a
        uid and the securityContext claiming to match it drift apart.
      '';
    };

    identityRange = mkOption {
      type = types.submodule {
        options = {
          lower = mkOption {
            type = types.ints.positive;
            default = 3000;
          };
          upper = mkOption {
            type = types.ints.positive;
            default = 3999;
          };
        };
      };
      default = { };
      description = ''
        The band `identities` uid/gid numbers must fall inside. Asserted, not advised.

        A cross-host registry only means anything if its numbers are ones no host will hand out on
        its own, and the ranges below it are exactly the ranges that get handed out:

        - Under 1000 is the system range. NixOS and every distro allocate here AUTOMATICALLY,
          descending from 999, whenever an account is created without an explicit number. Those
          allocations are recorded in host-local state, so the same service gets 995 on one machine
          and something else on the next -- which is the precise failure this registry exists to
          prevent. Adopting a number a host already auto-allocated (995, say) writes that accident
          into the fleet's shared vocabulary and guarantees a future collision, because the next
          host is free to give 995 to something else entirely.
        - 1000 upward is where human logins begin.

        So service identities get their own band, deliberately above both. The default matches the
        number `groups`' own documentation already uses in its example (3100).

        WIDEN IT IF YOU MUST, but do it here, visibly, once -- rather than by dropping an
        out-of-band number into `identities` and having nothing say so.

        `groups` IS checked against this same band -- it holds cross-host shared groups this fleet
        hands out, which is exactly what the band is for. Platform-named device groups live in
        `deviceGroups` instead, with their own low band, because they need the opposite policy.
      '';
    };
  };
}
