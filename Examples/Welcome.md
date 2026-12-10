<h1 align="center">Readme</h1>

<p align="center">
<img src="https://img.shields.io/badge/swift-6-F05138">
<img src="https://img.shields.io/badge/macOS-15%2B-555555">
</p>

![build](https://img.shields.io/badge/build-passing-2ea44f) ![license](https://img.shields.io/badge/license-MIT-blue)

A markdown reader where the rendered text is also the editor. Click anywhere and type, the syntax only shows up on the line you are on.

## Inline

Text can be **bold**, *italic*, ***both***, ~~struck~~ or `inline code`. Links look like [this one](https://swift.org) and open with Command-click. Bare urls work too: https://www.apple.com.

Jump to [the table](#tables) or read the [project notes](notes.md).

## Lists

- Plain bullet
- Another one
  - Nested item
  - And a sibling
    - Deeper still
1. First step
2. Second step
3. Third step

### Tasks

- [x] Open a file
- [x] Edit it in place
- [ ] Click a box to toggle it
- [ ] Press Return to continue the list

## Quote

> Good tools stay out of the way.
> A second line in the same quote.

> [!NOTE]
> Callouts get a highlighted label.

## Code

```swift
struct Greeter {
    let name: String

    func greet() -> String {
        // say hello
        "Hello, \(name)! You have 3 messages."
    }
}
```

```bash
# build and run
swift build -c release && open build/Readme.app
```

## Tables

| Shortcut | Action |
| -------- | ------ |
| Cmd-B    | Bold |
| Cmd-K    | Link |
| Cmd-/    | Source |

---

## Last section

Select text and press Cmd-K to make a link, or paste a url over a selection. Headings go from Cmd-1 to Cmd-6.
