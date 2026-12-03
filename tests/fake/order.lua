-- The game services of the headless game simulation, in the order the
-- simulation installs them. One name is one file under tests/fake. A new
-- fake goes here, in its place; the shared loader never changes.
-- Order: a service may use what the services before it installed. The
-- clock comes first because recorders stamp their lines with its time,
-- the secret service comes before the frames whose widths may be
-- secret, the frames come before the events that register on them, and
-- the casts come after the units whose records they read. The layout
-- engine comes after the frames whose width it computes, and the options
-- service layers the widgets of the page on the frames, so it comes
-- after them. The curves come after the chat service, which owns the
-- Enum table that names their type.
return {
    "clock",
    "secret",
    "ui",
    "layout",
    "options",
    "events",
    "unit",
    "cast",
    "group",
    "instance",
    "messages",
    "chat",
    "curve",
    "slash",
    "metadata",
    "api",
}
