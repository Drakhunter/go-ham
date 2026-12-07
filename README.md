# GoHam! v2.0 — Session Cockpit, Prep Radar, Smart Merchant & Alt Ledger

**GoHam! v2.0** is a practical, zero-bloat utility cockpit for **World of Warcraft: Forever** (`Interface: 16001`, Client `1.60.1`). It tracks real-time leveling and gold efficiency, catches gear/bag/supply gaps before you leave town, automates vendor repair & junk selling safely, tracks custom farm goals with live ETAs, and indexes every character's bags, bank, gold, rested XP, professions, and lockouts.

---

## Core Modules

### 1. Live Cockpit HUD (`UI\CockpitHUD.lua`) & Session Engine (`Systems\SessionEngine.lua`)
- **Live Telemetry Strip**: Draggable, scalable, compact-capable HUD showing **XP/h & ETA to Ding** (plus Mobs-to-Ding), **Net Gold/h** (auto-deducting repairs/expenses and avoiding vendor double-counting), **Free Bag Slots & Lowest Armor Durability %**, and **Kills/h**.
- **At Max Level**: Automatically switches the XP slot to **Rep/h** (for your watched faction) or **Kills/h**.
- **AFK Auto-Pause**: Automatically pauses session timers after 3 minutes of inactivity and resumes on your next kill, spell, or loot.
- **Session Ledger & History**: Per-item loot ledger with vendor values, zone-by-zone efficiency breakdown, one-click Chat Reports (`Say`/`Party`/`Guild`), and an archive of your last 30 sessions.

### 2. Town Prep Radar & Bag Optimizer (`Systems\PrepEngine.lua`, `Systems\MerchantEngine.lua`)
- **Readiness Score (0–100%)**: Checks Armor Durability, Free Bag Space, Hearthstone bind & cooldown, Potions/Bandages, Food & Water (automatically skips Water for Warriors/Rogues), Class Supplies (Hunter ammo, Warlock shards, Shaman Ankh, Mage runes, Rogue tools/powder/tea), and core armor slots.
- **City Prep Reminder**: Gently alerts you once per rested zone visit when durability, bags, or supplies need attention.
- **Smart Merchant Quick-Bar**: Docked onto `MerchantFrame` with 1-click **Sell Greys** (respecting a 12-stack buyback safety limit and your **Protected Keep-List**) and **Auto-Repair** (optional Guild Bank repair first).
- **Bag Trash & Smart Quest Item Auditor**: Toggle between **Bag Trash** (cheapest stacks to drop) and **Quest Items** (`DONE`, `LEFTOVER`, `GREY Q` out-leveled quests, `STARTS Q`, `TURN IN`, `ACTIVE`, plus a reusable Dungeon Key safe-list) — also shown live directly on item tooltips!

### 3. Custom Farm Goals (`Systems\GoalEngine.lua`)
- Track **Gold**, **Item / Material**, **Target Level**, **Watched Faction Reputation**, or **Session Kills** with real-time progress bars, live ETAs based on your current pace, and optional HUD pinning directly beneath the Cockpit bar.

### 4. Cross-Character Alt & Bank Ledger (`Systems\AltLedger.lua`)
- Indexes **Gold, Level, Zone, Hearthstone Bind, Free Bags, Professions, Active Lockouts, Bags, and Bank** across all characters on your realm.
- **Offline Rested XP Estimator**: Calculates accrued rested XP for logged-out alts.
- **Account-Wide Search & Tooltips**: Search any item across every alt's bags and bank, plus automatic item tooltips showing per-alt ownership counts and stack/unit vendor value.

### 5. Clean QoL Automation (`Systems\QoLEngine.lua`)
- Optional toggles (all Shift-bypassable) for **Faster Auto-Loot**, **Auto-Accept Quests**, **Safe Auto-Turn-In** (never auto-picks multi-choice rewards), and **Single-Option Gossip Skip**.

### 6. Spec-Aware Smart Consumable Bar & Active-Buff Overlay (`Systems\ConsumableEngine.lua`, `UI\ConsumableBar.lua`)
- **Combat-Safe 1-Click Action Bar** (`SecureActionButtonTemplate`): Always puts the #1 best consumable per slot on your bar without digging through bags (Buff Food, Elixir/Flask/Scroll, Weapon Oil/Stone/Poison, Heal Pot/Healthstone, Mana Pot/Gem, Bandage, Recovery Food, Drinking Water, Hearthstone) and binds **Right-Click** to the #2 runner-up!
- **Active-Buff & Expiring-Buff Overlay**: Shows live remaining timers (`24m`) and green borders for active Buff Food, Elixirs/Flasks, and Weapon Enchants, pulsing amber when `< 5m` remains.
- **Automatic Class/Spec Stat Scoring**: Uses `ForeverLevelingBiS_API` live stat weights & Hit/Defense cap status when available (or talent/gear auto-detection), parsing live English/German tooltips.

### 7. Optional Ecosystem Integrations (`Systems\Integrations.lua`)
- **ForeverLevelingBiS**: Uses exact BiS spec weights for Consumables and protects carried BiS upgrades from appearing in Bag Trash quick-drop suggestions.
- **ForeverFriends**: Automatically suppresses duplicate Alt-count tooltip lines when ForeverFriends tooltips are active and shows Squad item counts (`+X Squad`) on Item Farm Goals.
- **ChronicleWeaver**: Recognizes deliverable Library Books as `[LORE]` in the Quest Item Audit (and already-turned-in books as `[DONE]`), protecting undelivered books from Bag Trash suggestions.
- **ForeverDungeonJournal**: Shows an in-instance Dungeon Quests check (`DONE` / `ACTIVE` / `MISSING`) in `PREP` and tracks per-run Dungeon Economics (`Dungeon Runs` view in `SESSION`).
- **TheSummonersUnion**: Alerts via Callout Banner and Cockpit HUD tooltip if a party member or target (or their guild) is flagged in `SummonersUnionDB`.
- **ZygorGuidesViewerForever**: Protects items used in your current/next 5 Zygor guide steps (`[GUIDE]`) in the Quest Item Audit and shows your active guide step in `GOALS` & Cockpit tooltips.
- **Sparkles & WhisperMessenger**: Tracks gathering/trade-goods mats/hour in `SESSION` and displays a clickable `[W: N]` unread whisper badge next to the Cockpit HUD.

---

## Slash Commands
- `/goham` (or `/ham`, `/gh`) — Toggle the GoHam! Command Hub
- `/goham session` — Open Session Cockpit & Loot Ledger
- `/goham prep` — Open Town Prep Radar & Bag Optimizer
- `/goham quests` — Open Bag Quest Item Audit (inside PREP)
- `/goham goals` — Open Farm Goals
- `/goham alts` — Open Alt & Bank Ledger + Item Search
- `/goham forge` — Open Settings & QoL Studio
- `/goham pause` — Pause / Resume session timer
- `/goham bar` — Toggle Smart Consumable Bar
- `/goham hud` — Toggle Cockpit HUD
- `/goham lock` — Lock / Unlock Cockpit HUD dragging
- `/goham reset` — Reset HUD & Hub positions
- `/goham help` — Print command list

---

## Verification & Assets
Run the automated verification suite (TOC, 32-bit RGBA TGA headers, Lua 5.1 syntax & local limits, WoW 1.60.1 safety, cross-module API check):
```bash
python3 tools/verify_addon.py
```

Regenerate custom `.tga` textures in `GoHam/Media/`:
```bash
python3 tools/generate_assets.py
```
