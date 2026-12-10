/// The text behind "Copy AI Guide". Paste it into any AI chat, add the look you want, save the reply as a .json file and import it.
enum ThemeGuide {
    static let markdown = #"""
# Making a theme for Readme

Readme is a macOS markdown editor. A theme is one small JSON file that sets the colors of the rendered text. You are writing that file for me.

Ask me for the look I want if I have not said. Then reply with the JSON in a single code block and nothing else around it, so I can save it as `name.json` and import it.

## Format

```json
{
  "name": "Ember",
  "appearance": "dark",
  "font": "serif",
  "prism": false,
  "colors": {
    "background": "#17110F",
    "text": "#EADBCF",
    "secondary": "#A8927F",
    "marker": "#6E5A4C",
    "accent": "#FF8A4C",
    "codeText": "#F2B36E",
    "codeBackground": "#221915",
    "inlineCodeBackground": "#2B211B",
    "rule": "#3A2C24",
    "quoteBar": "#5A4334",
    "keyword": "#FF7A90",
    "string": "#B5D17A",
    "number": "#FFC857"
  }
}
```

## Fields

| Field | Required | Meaning |
|---|---|---|
| `name` | yes | Shown in Settings, 40 characters at most. The file is saved under this name. |
| `appearance` | yes | `"light"` or `"dark"`. Sets the window controls, scrollbars and selection to match. |
| `font` | no | `"sans"`, `"serif"` or `"mono"`. Leave it out to keep the user's own choice. |
| `prism` | no | `true` draws the animated prism light behind the text on pure black. Only use it with a dark theme, and set `background` to `#000000`. |
| `colors` | no | Any of the keys below. A key you leave out keeps the built-in color for that appearance. |

## Color keys

All values are 6 digit hex, like `"#1A2B3C"`. No alpha, no names, no `rgb()`.

| Key | Used for |
|---|---|
| `background` | The page |
| `text` | Body text and headings |
| `secondary` | Quotes, list numbers, captions, heading level 6 |
| `marker` | Syntax markers like `**` and `#` when they show, list bullets and code comments |
| `accent` | Links, the caret, checkboxes, bullets, the selection tint |
| `codeText` | Text inside inline code and code blocks |
| `codeBackground` | Fenced code block boxes |
| `inlineCodeBackground` | The box behind `inline code` |
| `rule` | Horizontal rules and heading underlines |
| `quoteBar` | The bar beside block quotes |
| `keyword`, `string`, `number` | Syntax colors in code blocks |

## Rules for a good theme

1. `text` on `background` needs a contrast ratio of at least 4.5 to 1. `secondary` needs at least 3 to 1.
2. `marker` is meant to be quiet, but still visible. Aim for about 2 to 1 against the background.
3. `codeBackground` should sit a small step away from `background`, lighter on dark themes and darker on light ones. `inlineCodeBackground` goes one step further.
4. `accent` must stand out from `text`, because links and text share lines.
5. Give `keyword`, `string` and `number` clearly different hues. Keep them readable on `codeBackground`.
6. Do not use pure white text on pure black unless asked. Slightly off values read better.
7. Prefer 5 or 6 related hues over a rainbow. One accent, one warm and one cool syntax color is usually enough.
8. Output valid JSON: double quotes, no comments, no trailing commas.

## Checklist before you reply

- `appearance` matches the actual brightness of `background`.
- Every color is a 6 digit hex string and every key is spelled exactly as above.
- The reply is only the JSON code block.
"""#
}
