![GitHub Downloads (DMG and ZIP, all releases)](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fpadrewin%2FHyperlink%2Fbadges%2Fdownloads.json&logo=files&logoColor=white)
![GitHub Actions Workflow Status](https://img.shields.io/github/actions/workflow/status/padrewin/Hyperlink/xcode-build.yml?logo=GitHub&label=GitHub%20Build)

# Hyperlink

Hyperlink is a macOS menubar app that effortlessly grabs the URL from your active browser tab and copies it to your clipboard. Press a shortcut, get the link. That's it.

![Hyperlink settings](docs/images/settings-general.jpg)

<details>
  <summary>Video</summary>

https://github.com/user-attachments/assets/e94077d7-8b0b-453b-8c21-656d2c580738

</details>

## Features

- **One shortcut, one link:**  
  Press `⇧⌘C` in your browser and the current tab's URL is on your clipboard. (this is the default Arc's Copy URL shortcut, I got used to that lol)

- **Works in your browser:**  
  Safari, Chrome, Arc, Edge, Brave, Firefox, Opera, Vivaldi, Zen, SigmaOS and Dia. Turn off the ones you don't want.

- **Copy as Markdown:**  
  `⌥⇧⌘C` copies `[title](link)`, ready for GitHub, Notion or Obsidian.

- **Clean links:**  
  Tracking parts such as `utm_source` and `fbclid` are left out. You can turn this off.

- **Your choice of feedback:**  
  A short message on screen, a notification or nothing, with or without a sound.

- **Your own shortcuts:**  
  Record any combination with ⌘, ⌥, ⌃ or ⇧. They only work while a browser is in front, so other apps keep theirs.

- **Stays out of the way:**  
  Lives in the menu bar, with no Dock icon, and updates itself.

- **Looks at home on macOS:**  
  Liquid Glass on macOS 26 and later. Needs macOS 15 or later.

## Installation

You can find the installation steps below:
- [**How to install — WIKI**](https://github.com/padrewin/Hyperlink/wiki/%F0%9F%93%98-Hyperlink-%E2%80%93-Wiki#%EF%B8%8F-how-to-install)

### Build from Source

1. **Clone the Repository:**

   ```bash
   git clone https://github.com/padrewin/Hyperlink.git
   cd Hyperlink
   ```

2. **Open `Hyperlink.xcodeproj` in Xcode** and press Run (`⌘R`). `⌘U` runs the tests.

## Star History

<a href="https://www.star-history.com/#padrewin/Hyperlink&Date">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=padrewin/Hyperlink&type=Date&theme=dark" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=padrewin/Hyperlink&type=Date" />
   <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=padrewin/Hyperlink&type=Date" />
 </picture>
</a>
