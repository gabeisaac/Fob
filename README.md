# <img src="Images/fob.png" alt="" width="38" height="38" align="absmiddle"> Fob

Fob is a macOS app that runs a command on a computer you already reach over SSH. Each computer gets its own buttons. Press one, and Fob runs that command on that machine.

A password is used once to install a login key and is not saved. Later commands use that key. Nothing is sent anywhere except through SSH to the machine you configure.

## Download

The Mac app needs macOS 13 or later. The latest build is a zip on the [GitHub releases page](https://github.com/gabeisaac/Fob/releases/latest). Unzip it and move `Fob.app` to `/Applications`. The app is ad-hoc signed. It is not sandboxed, because it has to launch `/usr/bin/ssh` and read the key it creates.

The iPhone app is installed from [Shrimpweb Repo](https://shrimpweb.com/altstore/), an AltStore and SideStore source:

- [Add to AltStore](altstore://source?url=https%3A%2F%2Fshrimpweb.com%2Faltstore%2Fapps.json)
- [Add to SideStore](sidestore://source?url=https%3A%2F%2Fshrimpweb.com%2Faltstore%2Fapps.json)

The latest Mac build is on the GitHub releases page. The iPhone app on Shrimpweb Repo is Fob 1.0.1.

Check for Updates looks at the latest GitHub release. Fob also looks once each day, on launch or while it stays open. When a newer build is available, Update appears in the toolbar. Nothing installs until you press it. Fob then downloads the release, installs it, and restarts.

## Before the first command

Add a machine and choose Pair. A password there is used once to install a login key and is not saved. Fob can offer starter buttons: Disk, Uptime, and Who is logged in. Reboot and Shut down stay off until you add them. Those two need a passwordless sudo rule. The password is not sent. Machine Settings shows the rule and can copy it.

Trust host key and Replace saved host key are in Machine Settings, for when the host key is new or has changed. Ordinary commands still refuse a key this Mac has not accepted.

## Using it

All devices is the home screen. The machines are a grid, in the same order as the sidebar.

<img src="Images/devices.png" width="720" alt="The Fob All devices window">

Open a machine to see its buttons. The command is written under the name.

<img src="Images/buttons.png" width="720" alt="Buttons for one machine">

Ask before running is on for a new button. Cancel sends nothing. Show the result stays off until you turn it on, and then the output opens in a window you can scroll and copy. A failure flashes Failed and puts the first line in a banner. While a command runs, Stop is beside the spinner and in the menu bar. Stop ends that command and closes the connection. It is not reported as sent.

One command runs at a time on a machine. Right-click a machine or a button for Open, Settings, Move Up, Move Down, and Remove. Right-click does not run a command. Drag a machine in the sidebar to reorder it. The grid follows that order.

Removing a machine takes it out of Fob and leaves the login key on the machine. The remove dialog can also delete that one public key from the machine. The key on this Mac stays, even if this was the last machine. The password is not asked. If Fob cannot log in, the machine stays in the list and the banner says the key is still there.

The menu bar shows one machine's buttons. Settings chooses which machine, and it starts as the first one. Closing the window leaves the menu bar item running. Quit Fob is what actually quits.

Appearance follows the Mac, or you can choose Light or Dark in Settings. Export machines and Import machines save the list. The login key stays on this Mac.

The first launch starts with no machines. An Add Device button sits in the middle of the window, with the same password sentence. Machines and buttons live in:

```text
~/Library/Application Support/Fob/store.json
```

The login key is `id_ed25519` in that same folder.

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

The same sources are also a Swift package. With a Swift 6 toolchain, `swift test` builds `FobCore` without opening the project. The package build is the library and the tests. Use the Xcode build above when you want the app bundle, the icon, and the menu bar item.

## iPhone

The phone app is the same buttons, installed from [Shrimpweb Repo](https://shrimpweb.com/altstore/) with AltStore or SideStore. It does not use the Mac’s `ssh` program. The phone speaks SSH itself, stores its own key, and keeps its own machine list. A password is still used once and then forgotten.

The iPhone has to be on the same network as the computer, or on a network that can reach it, before Pair will work. Keep the app open while a command is running. iOS can suspend it if you leave.

To build it yourself, open the project, choose the FobPhone scheme, and plug in the iPhone. Under Signing & Capabilities, set the team to your Apple ID and switch the phone target to Automatically manage signing. Run. A free Apple ID install lasts about a week, then you run it from Xcode again. Nothing here is an App Store build.

The phone’s list is separate from the Mac’s. Add the machine again on the phone. Host, user, and Pair are on Add Machine. Appearance is at the top of Settings. Deleting a machine asks first, and can also remove the login key Fob installed. A key you created on the phone stays on the phone.

## Layout

`FobCore` is the part with no user interface: address checks, the exact `ssh` arguments, reading a command's result, and the JSON store. The app target is the window, the menu bar, and settings.

A command does this, on a background process, one button at a time for that machine:

1. Ask before running, when that button is set to ask. Cancel sends nothing.
2. Run the command with `/usr/bin/ssh`, the saved key, and the machine's timeout.
3. A success clears the banner and flashes Sent. A failure flashes Failed and shows the first line. Show the result opens the output only when that button asks for it.

Hosts are checked before they are placed in a command. `ssh` is `/usr/bin/ssh` with separate arguments, not a shell on this Mac. `-i` is added only when a key path is set. A password is never an argument. Pairing uses it once, through a short-lived askpass file, to install the login key.
