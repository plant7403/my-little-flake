# Dual-namespace compat alias (reorg todo 19) — landed FIRST, before any split.
#
# Contract:
# - `modules.*` is the FROZEN legacy namespace. Existing options stay where they
#   are until their owning split batch migrates them.
# - New options created by splits go under `myflake.*`.
# - When a split migrates `modules.<name>` -> `myflake.<name>`, THAT batch adds a
#   `lib.mkAliasOptionModule [ "modules" "<name>" ] [ "myflake" "<name>" ]` entry
#   to the `imports` list below, so old paths keep resolving. Old paths are never
#   removed in the same batch that migrates them (alias-first + registry-co-located).
# - This module itself defines no options (empty body = eval-neutral by construction).
{ lib, ... }:
{
  imports = [
    # Legacy alias: modules.gnome was renamed to modules.niri (2026-09-19,
    # GNOME not used — Niri+Noctalia only). Keep old path working for
    # any out-of-tree references or rollback configs.
    (lib.mkAliasOptionModule [ "modules" "gnome" ] [ "modules" "niri" ])
  ];
}
