# Changelog

## Update 01
- Godot 4.7 3D prototype in godot/ (two keyboard cars, spiked ball, jump, boost, release)

## Update 02
- Forward+ rendering with night and sunset skies
- Menu: Spike Rush or Classic soccer, stadium, team per player (Esc to return)
- Textured, glossy materials

## Update 03
- Detailed car model with spikes on the hood (extend when carrying)
- Ramming the car holding the ball steals it
- Camera follows the ball (Z toggles wide view, +/- or wheel zooms)
- HDR skies, grass texture, sweeping spotlights, cheering crowd, goal fireworks

## Update 04
- Bigger stadium: end stands, roof, hanging scoreboard, ad boards, corner floodlight towers, open sky
- Z cycles wide / follow / low camera
- Damage: ramming hurts, cars smoke below half health, explode at zero and respawn after 3 s; health bars

## Update 05
- Phones join the Godot game directly (HTTP 8080 + WebSocket 8081, no Rust server); 8 or more players
- Bigger pitch (64 x 40) and cleaner arena: LED boards, no crowd
- Real car crashes (bounce, stun, damage); a hit on the carrier drops the ball by physics
- Ball is caught only by the spikes; elsewhere it bounces off
- Zoom slider in menu, Z toggles wide/follow, low camera removed

## Update 06
- Glass-cube arena with neon frame, dim animated crowd, team-tinted pitch and goal zones
- Boost meter (starts at 33), big and small boost pads, meter shown on phones
- QR code and improved two-panel menu (match length, lighting, volume, music)
- Synthesised car, boost, crash, catch, goal and pickup sounds; crowd ambience
- Optional music: drop music.ogg or music.mp3 into godot/audio/
- Windows/macOS export presets and a GitHub Actions export workflow (untested)
