# The options page goes through the modern settings API with canvas rows

Status: accepted. Date: 2026-12-03.

The options page registers with `Settings.RegisterCanvasLayoutCategory` under the name "Healer OOM", then with `Settings.RegisterAddOnCategory`. The command opens it with `Settings.OpenToCategory` and the category's numeric id. The page is a canvas of hand-built rows. A check row is a check box, a label, and one line of note. A slider row adds a slider without a Blizzard template. The two drop-downs are drop-down buttons on the client's modern template and take their entries from the menu utility.

We chose this over the old interface-options functions because Forever ships the modern API, and the reference addon registers its page through it. The old functions still exist, but they are not the path the client documents. The page needs a canvas because the controls are laid out in rows by hand, not by a list layout. We keep the drop-downs on the client's menu so that they behave and look like the client. We keep the sliders free of a template so that the page owns their range and step.

The page owns its layout, its refresh through `OnRefresh`, and its status block. It reaches every settings call through a type check and a protected call, because the API may be absent when the addon loads. `PLAYER_LOGIN` tries once more. The page turns the mana reader's page-shown switch on `OnShow` and off on `OnHide`, so the exact percent is computed only while the page is shown.
