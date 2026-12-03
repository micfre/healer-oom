-- The game services of the headless game simulation, in the order the
-- simulation installs them. One name is one file under tests/fake. A new
-- fake goes here, in its place; the shared loader never changes.
return {
    "clock",
    "secret",
    "unit",
}
