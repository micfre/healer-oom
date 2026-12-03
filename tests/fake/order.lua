-- The game services of the headless game simulation, in the order the
-- simulation installs them. One name is one file under tests/fake. A new
-- fake goes here, in its place; the shared loader never changes.
-- Order: a service may use what the services before it installed. The
-- clock comes first because recorders stamp their lines with its time,
-- the secret service comes before the frames whose widths may be
-- secret, the frames come before the events that register on them, and
-- the casts come after the units whose records they read.
return {
    "clock",
    "secret",
    "ui",
    "events",
    "unit",
    "cast",
    "group",
    "instance",
    "messages",
    "chat",
    "slash",
    "metadata",
    "api",
}
