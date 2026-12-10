<img src="logo/readme-mark.svg" alt="" height="64">

# Readme

Site: https://md.mandrusia.com

A small macOS app that shows markdown files rendered and lets you edit them right there, no split pane.

The file on disk stays plain markdown. The rendered look is only text attributes on top of it, so saving never rewrites your file. Syntax like `**` or `#` is hidden on every line except the one you are typing in, which is when it shows up again.

## What it does

- Headings, emphasis, links, bare URLs, inline code, strikethrough, quotes, callouts, tables, rules and front matter.
- Fenced code blocks with light syntax colours. Hover one for Copy, and Run on shell, Python, JavaScript, Ruby, PHP, Perl, Lua, Swift, Go and AppleScript. Run asks first, then opens the code in Terminal.
- Task lists you can tick with a click, and Return continues lists and quotes.
- Images from relative paths and URLs, including badge rows and `<img>` tags in centered html blocks.
- Read, Edit and Source modes. Read mode lets you select text and click links and checkboxes without changing anything.
- Outline sidebar, sans, serif or mono, zoom, word count.
- Standard document behaviour from SwiftUI: autosave, versions, tabs, Open Recent.

## Settings and themes

Cmd-comma opens Settings. Appearance has translucency, a Liquid Glass word count and a prism style, which is the website's shader on pure black and follows the mouse. Themes imports a theme from a small JSON file. Copy AI Guide gives you a prompt that tells any AI how to write one, and `Examples/Themes/` has two to start from. Imported themes are stored in `~/Library/Application Support/Readme/Themes`.

## Keys

| Key | Action |
|---|---|
| Cmd-B, Cmd-I, Shift-Cmd-M, Shift-Cmd-X | Bold, italic, code, strikethrough |
| Cmd-K | Link, pasting a URL over a selection also makes one |
| Cmd-1 to Cmd-6, Option-Cmd-0 | Heading level, plain paragraph |
| Shift-Cmd-L, Option-Cmd-L, Cmd-' | Bullets, tasks, quote |
| Shift-Cmd-E | Edit or stop editing |
| Escape | Clear the selection, then leave edit mode |
| Cmd-/ | Source |
| Option-Cmd-O | Outline |
| Cmd-click | Open a link, `#anchors` jump to the heading |

## Build

```bash
./build.sh && open -a build/Readme.app Examples/Welcome.md
```

Needs Xcode 26 or newer and macOS 15. The package builds in Swift 5 language mode because the AppKit text drawing code fights strict concurrency.

## Layout

- `Markdown/` parses lines and turns them into attributes, plus the outline and code colours.
- `Editor/` has the NSTextView, the layout manager that draws boxes, bullets, checkboxes and images, and the SwiftUI wrapper.
- `App/` is the document, window, toolbar and menu commands.

## Not done

Nested lists inside quotes, reference style links and footnotes render as plain text. SVG badges depend on what NSImage can decode.
