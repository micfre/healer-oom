# Credits

This file records every source that this project took from or consulted. The licence of this project is GPL-3.0-or-later. See [LICENSE](LICENSE).

## What was copied

- The licence text. `LICENSE` is the GNU General Public License, version 3, as the Free Software Foundation publishes it at <https://www.gnu.org/licenses/gpl-3.0.txt>. The file came from the `LICENSE` of Efficient Quests, the owner's own project. It was checked word for word against the text of the Free Software Foundation on 2026-12-02. The text is the standard text. Only the line breaks and the Markdown headings differ.
- Nothing else. No addon code, test, fake, text, or asset was copied from any source.

## What was consulted for behaviour only

Both addons below are all rights reserved. The project read them to learn how the Forever client behaves. No code, text, or asset comes from them. Local copies sit under `prior_art/`, which git does not track.

### Stand and Announce (Healer)

- Source: the addon "Stand and Announce (Healer)" by Stand and Hit, version 1.1.0, from its manifest.
- Licence: all rights reserved.
- Status: not copied. Consulted for the behaviour of mana, death, and resurrection announcements, and for the use of secret values and protected tooltips.
- Consulted on: 2026-12-02.

### LayerSwap

- Source: the addon LayerSwap by Adam5288, version 1.14.68, from its manifest.
- Licence: all rights reserved.
- Status: not copied. Consulted for the behaviour of the options page, custom channels, and the modern settings API.
- Consulted on: 2026-12-02.

## Patterns that were mirrored

### Efficient Quests

- Source: the Efficient Quests addon by micfre, <https://github.com/micfre/efficient-quests>.
- Licence: GPL-3.0-or-later, as its manifest and its credits file state.
- Status: no file copied except the licence text above. Several things are mirrored as patterns: the layout of the repository, the shared loader that runs the manifest order, the form of the suites, the luacheck configuration, the `.gitattributes` and `.gitignore` rules, and the Docker commands of the CI workflow. The code of this project is its own.
- Mirrored on: 2026-12-02.

## Game documentation

The Warcraft Wiki pages on secret values and add-on restriction states were read for the signatures that the fakes follow. The generated API documentation of the Forever client was read for the same reason. Only the signatures were taken from them. Nothing was copied.
