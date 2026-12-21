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

## Update 07
- Massive pitch (96 x 60), bigger ball, faster cars; camera-side wall hidden
- Rocket League movement: jump, double-jump flip, boost flight with stick pitch and yaw
- Instant demolition by a supersonic car, respawn after 1 s (health system removed)
- Small glowing nitrous blobs spawn at random, some in the air
- Game feel: trauma camera shake, slow motion on goals, pop-up text, ball trail

## Update 08
- Teams of 1-10 cars per side: AI drives the cars nobody controls (chaser, formation, carry and release)
- Each phone drives the car nearest the ball and auto-switches; SWITCH button for manual
- Drive up walls by driving into them (jump to leave)
- Phone radar showing all cars and the ball

## Update 09
- Phone join: smarter address choice, other addresses listed, "page opened" indicator, slower close so pages load fully
- Stadium rebuilt as a curved bowl with roof, floodlight masts with light beams, city skyline
- Lighting: AgX tonemap, colour grading, coloured rim light, depth of field on the crowd, vignette

## Update 10
- Bigger arena (128 x 80) with rounded corners the ball bounces off; max 4 cars per side
- Spikes all round the car: the ball sticks anywhere on it; release only appears when holding the ball
- Goal replay, pause from the phone, match summary with Play again
- Random bot names; bots mix shooting, passing and dribbling, and collect nitrous
- Better car hopping (predicts the ball), nitrous bars for every car on screen
- Neon removed; gentler rumble with a vibration toggle on the phone

## Update 11
- Look system: Arcade Strikers (default), Vibrant broadcast, Storybook, Sunset arcade (menu: Look)
- Arcade Strikers: warm key light with sky-blue shadows, teal rim, pink/teal boards, ink outlines and toon shading on cars, ball and goals, open sky with clouds
- Modern goals with team-colour bands and a net grid; thicker pitch lines; impact sparks
- Dev: --lineup-cars and --lineup-goals preview modes (assets/options not committed)

## Update 12
- Bots menu option: Off (default) bots shadow the ball but never touch it; On they play for real
- Switching no longer jumps you into a bot that holds the ball
- Default game mode is now Classic soccer (physics ball); Spike Rush stays optional
