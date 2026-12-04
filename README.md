# <img src="Images/fob.png" alt="" width="38" height="38" align="absmiddle"> Fob

Fob is a button for the commands you already run. Give a computer Disk, Uptime, a script, or Reboot, then press it from the Mac window, the menu bar, or your iPhone. Fob runs that command on that computer over SSH.

Each computer keeps its own buttons. A password is used once to install a login key and is not saved. Later presses use the key. Nothing leaves your Mac or iPhone except the SSH connection to the computer you added.

<img src="Images/devices.png" width="720" alt="Fob showing three computers on the All devices screen">

## What you can do with it

- Keep the commands you repeat on a button, with a name, an icon, and the command written underneath. The whole button is the click.
- See every computer on All devices, then open one and show its buttons as a list or a grid.
- Ask before a command runs. Cancel sends nothing. Turn that off only for a command you want to run immediately.
- Leave Show the result off until you want the output. Then it opens in a window you can scroll and copy.
- Leave the window closed. The menu bar still has one computer's buttons. Quit is what actually quits.
- Use the same buttons on iPhone. The phone keeps its own list and its own key.

## Download

The Mac app needs macOS 13 or later. Download [Fob 1.0.5](https://github.com/gabeisaac/Fob/releases/latest), unzip it, and move `Fob.app` to Applications. The app is ad-hoc signed.

The iPhone app needs iOS 17 or later. Install Fob 1.0.5 from [Shrimpweb Repo](https://shrimpweb.com/altstore/) with AltStore or SideStore:

- [Add to AltStore](altstore://source?url=https%3A%2F%2Fshrimpweb.com%2Faltstore%2Fapps.json)
- [Add to SideStore](sidestore://source?url=https%3A%2F%2Fshrimpweb.com%2Faltstore%2Fapps.json)

The phone has to be on a network that can reach the computer before Pair will work. Keep Fob open while a command is running.

On the Mac, Check for Updates looks at the latest GitHub release, and Fob also looks once a day while it is open. When a newer build is available, Update appears in the toolbar. Nothing installs until you press it.

## Add a computer

Add a computer and choose Pair. Fob can start you with Disk, Uptime, and Who is logged in. Reboot and Shut down stay off until you add them, because those need a passwordless sudo rule. Machine Settings shows the rule and can copy it.

<img src="Images/buttons.png" width="720" alt="Buttons on one computer, each with an icon, a name, and a command">

Right-click a computer or a button for settings, reorder, and remove. Drag a computer in the sidebar to change the order. Removing a computer can also delete the login key Fob installed on it. The key on this Mac stays.

If a command fails, the button flashes Failed and the first line appears in a banner. Stop ends a command that is still running. One command runs at a time on a computer.

Appearance follows the Mac, or you can choose Light or Dark in Settings.

## Build and run

Open `Fob.xcodeproj` in Xcode 16 or later, or from the `Fob` directory:

```sh
xcodebuild -project Fob.xcodeproj -scheme Fob -destination 'platform=macOS' -derivedDataPath build build
open build/Build/Products/Debug/Fob.app
```

Run the tests:

```sh
swift test
```

`xcodebuild` comes with the full Xcode app. If `xcode-select -p` points at Command Line Tools only, point it at Xcode:

```sh
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
```

The same sources are also a Swift package. With a Swift 6 toolchain, `swift test` builds `FobCore` and the tests. Use the Xcode build when you want the app, the icon, and the menu bar item.

The iPhone app is the FobPhone scheme. Plug in an iPhone, set the team to your Apple ID, and turn on Automatically manage signing for that target. A free Apple ID install lasts about a week. The phone's list is separate from the Mac's, so add the computer again there.

`FobCore` is the shared part: address checks, the SSH command, and the saved list. A password is never an argument. Pairing uses it once to install the login key.

All rights reserved. You can read this source and use the apps yourself. Selling Fob, or a product that includes this source, needs permission from Gabe Isaac. See `LICENSE`.
