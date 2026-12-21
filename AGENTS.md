# Arcade Agent Instructions

## Project
- This is **Arcade: Spike Ball**, a Godot 4.8 local-multiplayer car-soccer game.
- The main Godot project lives in `godot/`. Read `godot/project.godot` before engine-specific changes.
- GDScript is the primary gameplay language. Follow the existing code and scene conventions; do not introduce another framework or plugin without a clear need.

## Skills
- Before a game-development task, inspect the installed skills under `.agents/skills/` and any other skill directory already present in the repository.
- Read the relevant `SKILL.md` and referenced files. Prefer Godot-specific skills for engine/API work and general game-development skills for design, physics, level design, AI, audio, UI, and production workflows.
- Treat skills as reference material, not permission to rewrite architecture. Check examples and APIs against this project's Godot 4.8 version and current code.
- If no relevant skill is present or accessible, proceed using Godot 4.8 conventions and state the limitation; do not invent skill contents.

## Working rules
1. Understand the implementation before editing. Trace callers, state, physics boundaries, networking, controller input, and UI dependencies affected by a change.
2. Preserve working systems unless explicitly asked to change them: six-player local multiplayer, phone-controller joining/input, bots, both game modes, driving, ball physics, goals/scoring, replay, pause, and match summaries.
3. Keep changes focused and incremental. Avoid broad refactors, unnecessary dependencies, placeholders, and unrelated formatting churn.
4. Match established GDScript style and Godot 4.8 APIs.
5. For gameplay or arena changes, consider both cars and ball: movement limits, collision/bounce behavior, goal detection, spawn positions, camera framing, and multiplayer readability must agree.
6. Prioritise responsive gameplay and a premium, spacious, slightly photorealistic stylised 2.5D presentation. The camera is an elevated broadcast-style sideline view. Avoid toy-like proportions, clutter, and effects that obscure play.
7. Never claim a change is tested unless it was actually run. When possible, run Godot headless parse/import checks and relevant tests; report exactly what was and was not verified.
8. For visual changes, use existing lineup/screenshot helpers where available. Check that cars, ball, goals, and the full pitch remain legible.
9. Use a dedicated branch and focused commit/PR for substantive changes. Do not force-push, merge, or change the default branch without explicit approval.
10. Explain important trade-offs briefly and call out remaining runtime verification.

## Project direction
- Shared-screen party game for up to six players, each using a phone as a controller.
- Gameplay comes first; the stadium should feel spacious and premium but remain visually secondary.
- Keep cars compact and believable, the ball readable, team colours distinct, and the full pitch/goals visible to the broadcast camera.
- Goals are recessed into the end structure. Cars may enter the goal mouth but must not drive around behind it; visible geometry and car/ball boundary logic must agree.
