# Phones can't open the page?

1. Phone and computer must be on the same Wi-Fi (not a guest network, not mobile data).
2. The menu shows "Page opened from ... ✓" once any phone reaches the game. If it never appears, the connection is being blocked.
3. Windows: allow Godot through the firewall for Private networks (Windows Security > Firewall > Allow an app).
   Mac: System Settings > Network > Firewall, allow incoming connections for Godot.
4. The menu lists "Other addresses". If the main one fails, try those (VPNs and virtual adapters can confuse it).
5. Still stuck: turn on a hotspot on the phone and join the computer to it, or use the computer's hotspot.
6. Ports used: 8080 (page) and 8081 (controls).
