-- Core of Healer OOM: the entry point of the addon. It creates the
-- namespace that every later module hangs off.

-- The game hands every file of one addon the addon's name as the first
-- vararg and the same private table as the second. That table is the
-- namespace. The game also exposes it under the addon's name; the
-- assignment below makes that true wherever this file runs.
local _, Addon = ...
HealerOOM = Addon or {}
