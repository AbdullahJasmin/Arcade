# Spike Ball — first playable test build

This is the current desktop build for testing the game and its phone-controller setup. The phone does not need a separate app; it connects through a browser.

## Download the game

1. Open the repository's **Actions** tab.
2. Open the latest successful **export-godot** workflow run.
3. Download the **spike-ball-desktop** artifact and extract it.

The artifact contains:

- **Windows:** `build/windows/SpikeBall.exe`
- **macOS:** `build/macos/SpikeBall.zip`

Extract the macOS ZIP before opening the app. These first builds are not code-signed or notarized, so Windows SmartScreen or macOS Gatekeeper may show an unsigned-app warning.

## Connect your phone

1. Start Spike Ball on your computer.
2. Connect your computer and phone to the same Wi-Fi network.
3. Leave the game on the lobby screen. It displays a QR code and a local URL.
4. Scan the QR code with your phone camera. If that does not work, open the displayed URL in Safari or Chrome.
5. Enter a name, choose Red or Blue, and tap **Join**.

The desktop game serves the controller page over TCP port **8080** and receives controls over TCP/WebSocket port **8081**. If the phone cannot connect, allow Spike Ball through your computer's firewall on a private network and check that the Wi-Fi network does not isolate connected devices.

## Start a match

Choose the game mode, match length, and number of cars per side, then press **START MATCH**.

For a solo test, set **Bots** to **On** so the other cars actively play. With Bots off, the unoccupied cars move around but do not compete for the ball.

## Controls

**Phone**

- Left stick: steer and drive
- BOOST: use boost
- JUMP: jump / flip
- RELEASE: release the ball when carrying it
- SWITCH: change to another car on your team
- PAUSE: pause or resume

**Optional keyboard controls**

| Player | Drive | Jump | Boost | Release |
|---|---|---|---|---|
| P1 | W A S D | Space | Shift | E |
| P2 | Arrow keys | Enter | Period | Slash |

**Desktop shortcuts**

- **Z:** switch between the broadcast-wide camera and the closer ball-follow camera
- **+ / -** or mouse wheel: zoom
- **Esc:** open the lobby/menu

## What to test

This is an early playable build. Please pay particular attention to driving feel, ball interactions, scoring, the camera framing, and whether phones stay connected during a match. The phone-controller path has automated local HTTP and WebSocket tests, but a real-device playtest is still needed to check Wi-Fi and touch behaviour on different phones.
