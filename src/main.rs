mod spike;

use axum::extract::ws::{Message, WebSocket, WebSocketUpgrade};
use axum::extract::{Query, State};
use axum::http::{header, HeaderMap};
use axum::response::{Html, IntoResponse};
use axum::{routing::get, Router};
use futures_util::{SinkExt, StreamExt};
use serde_json::{json, Value};
use std::collections::HashMap;
use std::sync::{Arc, Mutex};
use std::time::{Duration, SystemTime, UNIX_EPOCH};
use tokio::sync::mpsc;

const MAX_PLAYERS: usize = 8;
const MAX_ROOMS: usize = 200;

type Tx = mpsc::Sender<String>;
struct Room {
    game: spike::Game,
    host: Tx,
    phones: HashMap<String, Tx>,
}
type Rooms = Arc<Mutex<HashMap<String, Room>>>;

#[tokio::main]
async fn main() {
    let port: u16 = std::env::var("PORT").ok().and_then(|p| p.parse().ok()).unwrap_or(8080);
    let rooms: Rooms = Default::default();
    tokio::spawn(run_games(rooms.clone()));
    let app = Router::new()
        .route("/", get(|| async { Html(include_str!("../web/host.html")) }))
        .route("/play", get(|| async { Html(include_str!("../web/pad.html")) }))
        .route("/ws", get(upgrade))
        .with_state(rooms);
    let listener = tokio::net::TcpListener::bind(("0.0.0.0", port)).await.expect("port in use");
    println!("\nOpen http://localhost:{port} on the big screen.\n");
    axum::serve(listener, app).await.unwrap();
}

/// 60 updates a second for every room. Slow clients drop frames instead of lagging.
async fn run_games(rooms: Rooms) {
    let mut tick = tokio::time::interval(Duration::from_micros(16_667));
    loop {
        tick.tick().await;
        for room in rooms.lock().unwrap().values_mut() {
            for id in room.game.step() {
                if let Some(tx) = room.phones.get(&id) { let _ = tx.try_send(json!({"buzz": 80}).to_string()); }
            }
            let _ = room.host.try_send(json!({"state": &room.game}).to_string());
        }
    }
}

async fn upgrade(ws: WebSocketUpgrade, headers: HeaderMap, Query(q): Query<HashMap<String, String>>,
                 State(rooms): State<Rooms>) -> impl IntoResponse {
    ws.max_message_size(1024).on_upgrade(move |socket| async move {
        if q.get("role").map(String::as_str) == Some("host") {
            host(socket, headers, rooms).await
        } else {
            phone(socket, q, rooms).await
        }
    })
}

/// Address phones should open. "localhost" is swapped for the computer's Wi-Fi address.
fn public_url(headers: &HeaderMap) -> String {
    if let Ok(url) = std::env::var("PUBLIC_URL") { return url.trim_end_matches('/').to_string(); }
    let get = |k: &str| headers.get(k).and_then(|v| v.to_str().ok());
    let mut host = get(header::HOST.as_str()).unwrap_or("localhost:8080").to_string();
    if host.starts_with("localhost") || host.starts_with("127.") {
        let ip = std::net::UdpSocket::bind("0.0.0.0:0")
            .and_then(|s| { s.connect("10.255.255.255:1")?; s.local_addr() });
        if let Ok(a) = ip {
            host = format!("{}:{}", a.ip(), host.split(':').nth(1).unwrap_or("80"));
        }
    }
    format!("{}://{host}", get("x-forwarded-proto").unwrap_or("http"))
}

fn new_code(taken: &HashMap<String, Room>) -> String {
    let mut n = SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_nanos() as u64;
    loop {
        n = n.wrapping_mul(6364136223846793005).wrapping_add(1);
        let code: String = (0..4).map(|i| (b'A' + ((n >> (16 + i * 8)) % 26) as u8) as char).collect();
        if !taken.contains_key(&code) { return code; }
    }
}

async fn host(socket: WebSocket, headers: HeaderMap, rooms: Rooms) {
    let (tx, mut rx) = mpsc::channel::<String>(4);
    let code = {
        let mut all = rooms.lock().unwrap();
        if all.len() >= MAX_ROOMS { return; }
        let code = new_code(&all);
        let url = format!("{}/play?code={code}", public_url(&headers));
        let qr = qrcode::QrCode::new(&url).map(|c| c.render::<qrcode::render::svg::Color>()
            .min_dimensions(220, 220).build()).unwrap_or_default();
        let _ = tx.try_send(json!({"code": code, "url": url, "qr": qr}).to_string());
        all.insert(code.clone(), Room { game: spike::Game::new(), host: tx, phones: HashMap::new() });
        code
    };
    let (mut out, mut input) = socket.split();
    loop {
        tokio::select! {
            Some(m) = rx.recv() => if out.send(Message::text(m)).await.is_err() { break },
            m = input.next() => if !matches!(m, Some(Ok(_))) { break },
        }
    }
    rooms.lock().unwrap().remove(&code); // phones' channels close with the room
}

async fn phone(mut socket: WebSocket, q: HashMap<String, String>, rooms: Rooms) {
    let get = |k: &str| q.get(k).cloned().unwrap_or_default();
    let (code, id) = (get("code").to_uppercase(), get("id"));
    let name: String = get("name").chars().take(10).collect();
    let (tx, mut rx) = mpsc::channel::<String>(4);
    let joined = match rooms.lock().unwrap().get_mut(&code) {
        None => Err("Room not found"),
        Some(r) if !r.phones.contains_key(&id) && r.phones.len() >= MAX_PLAYERS => Err("Room is full"),
        Some(r) => {
            if !r.game.players.contains_key(&id) { r.game.add(&id, name); }
            r.phones.insert(id.clone(), tx.clone());
            Ok(r.game.players[&id].team)
        }
    };
    let team = match joined {
        Ok(t) => t,
        Err(e) => { let _ = socket.send(Message::text(json!({"error": e}).to_string())).await; return; }
    };
    let _ = tx.try_send(json!({"team": team}).to_string());
    let (mut out, mut input) = socket.split();
    let mine = tx.downgrade();
    drop(tx);
    loop {
        tokio::select! {
            m = rx.recv() => match m {
                Some(m) => if out.send(Message::text(m)).await.is_err() { break },
                None => break,
            },
            m = input.next() => {
                let Some(Ok(msg)) = m else { break };
                let Ok(v) = serde_json::from_str::<Value>(msg.to_text().unwrap_or("")) else { continue };
                let mut all = rooms.lock().unwrap();
                let Some(p) = all.get_mut(&code).and_then(|r| r.game.players.get_mut(&id)) else { continue };
                let axis = |k: &str| (v[k].as_f64().unwrap_or(0.0) as f32).clamp(-1.0, 1.0);
                let (x, y) = (axis("x"), axis("y"));
                let len = x.hypot(y).max(1.0);
                (p.ix, p.iy) = (x / len, y / len);
                if v["tap"] == true { p.pressed = true; }
                if v["jump"] == true { p.jump = true; }
                if v["release"] == true { p.release = true; }
            }
        }
    }
    // Only remove the player if this phone hasn't already reconnected
    if let Some(r) = rooms.lock().unwrap().get_mut(&code) {
        let current = mine.upgrade().is_some_and(|m| r.phones.get(&id).is_some_and(|a| a.same_channel(&m)));
        if current {
            r.phones.remove(&id);
            r.game.remove(&id);
        }
    }
}
