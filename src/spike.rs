//! Spike Ball: cars catch the ball on their spikes, drive with it and release it.
use serde::Serialize;
use std::collections::BTreeMap;

pub const W: f32 = 1600.0;
pub const H: f32 = 900.0;
const GOAL: f32 = 150.0; // half height of the goal mouth
const PR: f32 = 30.0;
const BR: f32 = 18.0;
const DT: f32 = 1.0 / 60.0;

#[derive(Serialize)]
pub struct Player {
    pub name: String,
    pub team: usize,
    pub x: f32,
    pub y: f32,
    pub z: f32,
    #[serde(skip)] vz: f32,
    #[serde(skip)] pub jump: bool,
    #[serde(skip)] pub release: bool,
    #[serde(skip)] vx: f32,
    #[serde(skip)] vy: f32,
    #[serde(skip)] pub ix: f32,
    #[serde(skip)] pub iy: f32,
    #[serde(skip)] pub pressed: bool,
    #[serde(skip)] cool: f32,
    #[serde(skip)] no_catch: f32,
    pub ax: f32,
    pub ay: f32,
}

#[derive(Serialize)]
pub struct Game {
    pub players: BTreeMap<String, Player>,
    pub ball: [f32; 2],
    #[serde(skip)] bv: [f32; 2],
    pub bz: f32,
    #[serde(skip)] bvz: f32,
    pub carrier: Option<String>,
    held: f32,
    pub score: [u32; 2],
    pub time: f32,
    pause: f32,
}

impl Game {
    pub fn new() -> Self {
        Game { players: BTreeMap::new(), ball: [W / 2.0, H / 2.0], bv: [0.0; 2], bz: BR, bvz: 0.0, carrier: None,
               held: 0.0, score: [0, 0], time: 180.0, pause: 0.0 }
    }

    pub fn add(&mut self, id: &str, name: String) {
        let count = |t| self.players.values().filter(|p| p.team == t).count();
        let team = if count(0) <= count(1) { 0 } else { 1 };
        let x = if team == 0 { W * 0.25 } else { W * 0.75 };
        let y = 150.0 + count(team) as f32 * 190.0;
        let ax = if team == 0 { 1.0 } else { -1.0 };
        self.players.insert(id.into(), Player { name, team, x, y, z: 0.0, vz: 0.0, jump: false, release: false, vx: 0.0, vy: 0.0, ix: 0.0, iy: 0.0,
            pressed: false, cool: 0.0, no_catch: 0.0, ax, ay: 0.0 });
    }

    pub fn remove(&mut self, id: &str) {
        self.players.remove(id);
        if self.carrier.as_deref() == Some(id) { self.carrier = None; }
    }

    fn kickoff(&mut self) {
        self.ball = [W / 2.0, H / 2.0];
        self.bv = [0.0; 2];
        (self.bz, self.bvz) = (BR, 0.0);
        self.carrier = None;
        let mut n = [0, 0];
        for p in self.players.values_mut() {
            p.x = if p.team == 0 { W * 0.25 } else { W * 0.75 };
            p.y = 150.0 + n[p.team] as f32 * 190.0;
            (p.vx, p.vy, p.z, p.vz) = (0.0, 0.0, 0.0, 0.0);
            n[p.team] += 1;
        }
    }

    /// Advances one frame. Returns ids of phones that should vibrate.
    pub fn step(&mut self) -> Vec<String> {
        let mut buzz = vec![];
        if self.players.is_empty() { return buzz; }
        if self.time <= 0.0 {
            // Show the result, then start a new match
            self.time -= DT;
            if self.time < -6.0 { self.score = [0, 0]; self.time = 180.0; self.kickoff(); }
            return buzz;
        }
        if self.pause > 0.0 {
            self.pause -= DT;
            if self.pause <= 0.0 { self.kickoff(); }
            return buzz;
        }
        self.time -= DT;
        let mut thrown = false;
        let mut dashers = vec![];
        for (id, p) in self.players.iter_mut() {
            p.cool -= DT;
            p.no_catch -= DT;
            let len = p.ix.hypot(p.iy);
            if len > 0.2 { (p.ax, p.ay) = (p.ix / len, p.iy / len); }
            if p.jump && p.z <= 0.0 { p.vz = 650.0; }
            p.jump = false;
            p.vz -= 1800.0 * DT;
            p.z = (p.z + p.vz * DT).max(0.0);
            let carrying = self.carrier.as_deref() == Some(id.as_str());
            p.vx += (p.ix * 420.0 - p.vx) * 0.12;
            p.vy += (p.iy * 420.0 - p.vy) * 0.12;
            if p.pressed && p.cool <= 0.0 {
                p.vx = p.ax * 1100.0;
                p.vy = p.ay * 1100.0;
                p.cool = 1.2;
            }
            if carrying && (p.release || self.held > 5.0) {
                self.bv = [p.vx + p.ax * 700.0, p.vy + p.ay * 700.0];
                self.bvz = 180.0 + p.z;
                p.no_catch = 0.5;
                thrown = true;
            }
            p.release = false;
            p.pressed = false;
            p.x = (p.x + p.vx * DT).clamp(PR, W - PR);
            p.y = (p.y + p.vy * DT).clamp(PR, H - PR);
            if p.vx.hypot(p.vy) > 600.0 { dashers.push((id.clone(), p.x, p.y, p.team, p.z)); }
        }
        if thrown { self.carrier = None; }

        // A rival's dash knocks the ball loose
        if let Some(c) = self.carrier.clone() {
            self.held += DT;
            let p = &self.players[&c];
            let (x, y, team, z) = (p.x, p.y, p.team, p.z);
            let nose = [x + p.ax * 55.0, y + p.ay * 55.0];
            self.ball = [nose[0].clamp(BR, W - BR), nose[1].clamp(BR, H - BR)];
            self.bz = z + 30.0;
            if let Some(d) = dashers.iter().find(|d| d.3 != team && (d.4 - z).abs() < 60.0 && (d.1 - x).hypot(d.2 - y) < PR * 2.0) {
                let (dx, dy) = (x - d.1, y - d.2);
                let len = dx.hypot(dy).max(1.0);
                self.bv = [dx / len * 700.0, dy / len * 700.0];
                self.players.get_mut(&c).unwrap().no_catch = 0.7;
                self.bvz = 300.0;
                self.carrier = None;
                buzz.extend([c, d.0.clone()]);
            } else if (nose[0] <= BR || nose[0] >= W - BR) && (nose[1] - H / 2.0).abs() < GOAL && z < 170.0 {
                self.score[if nose[0] <= BR { 1 } else { 0 }] += 1;
                self.carrier = None;
                self.pause = 2.0;
                buzz.extend(self.players.keys().cloned());
            }
            return buzz;
        }

        let [mut bx, mut by] = self.ball;
        bx += self.bv[0] * DT;
        by += self.bv[1] * DT;
        self.bv = [self.bv[0] * 0.985, self.bv[1] * 0.985];
        self.bvz -= 900.0 * DT;
        self.bz += self.bvz * DT;
        if self.bz < BR {
            self.bz = BR;
            self.bvz = if self.bvz < -120.0 { -self.bvz * 0.6 } else { 0.0 };
        }
        if by < BR || by > H - BR { self.bv[1] = -self.bv[1]; by = by.clamp(BR, H - BR); }
        if bx < BR || bx > W - BR {
            if (by - H / 2.0).abs() < GOAL && self.bz < 200.0 {
                self.score[if bx < BR { 1 } else { 0 }] += 1;
                self.pause = 2.0;
                buzz.extend(self.players.keys().cloned());
            } else {
                self.bv[0] = -self.bv[0];
            }
            bx = bx.clamp(BR, W - BR);
        }
        self.ball = [bx, by];
        if self.pause <= 0.0 {
            if let Some((id, _)) = self.players.iter()
                .find(|(_, p)| p.no_catch <= 0.0 && (self.bz - p.z - 30.0).abs() < 60.0 && (p.x - bx).hypot(p.y - by) < PR + BR) {
                self.carrier = Some(id.clone());
                self.held = 0.0;
                buzz.push(id.clone());
            }
        }
        buzz
    }
}
