# Healer detection reads the assigned role only

Status: accepted. Date: 2026-12-03.

Healer detection asks one question and nothing else: `UnitGroupRolesAssigned("player")` must answer `"HEALER"`. The addon reads no class and no talent. This is gate 4, and it is the only healer test. The role is read at first use, again on every poll, and again when `ROLE_CHANGED_INFORM` or `GROUP_ROSTER_UPDATE` arrives. A change of role therefore works without a reload. When the role is not set, the status block and `/oom status` say that the role is not set and how to set it in the group frames.

We chose the assigned role because the player sets it and the group sees it. A class or a talent says what the player can do. It does not say what the player agreed to do in this group. The specification makes the role the only test, so a damage role never sends healer lines. The group gates use the no-argument forms `IsInGroup()`, `IsInRaid()`, and `GetNumGroupMembers()`. These answer for the instance group when there is one. A dungeon-finder group therefore passes the Party and Full Party types with no home group, as story 40 wants. The group size counts players, because `GetNumGroupMembers` has no pet argument on Forever.

The addon speaks only for the role that the player chose. A healer who forgets to set the role hears nothing, and the status block says why. A tank or damage dealer who sets the role to Healer gets the lines, because the role is the only test. Reading the role on every poll costs one call per half second and keeps the gate current. Both role events register through protected calls, so a build without one keeps the poll as its fallback.
