# Deckromancy

[![Play Deckromancy on itch.io](docs/media/play-on-itch.svg)](https://zahkros.itch.io/deckromancy)

Deckromancy is a hand-drawn tactical card game about raising an army from the dead. Darius has seized the Water of Life and left the city to dry up. Play as a necromancer, recruit fallen creatures, and fight your way through the city to take the water back.

Play free in your browser. Made by Gerappa Games for [Game Off 2026](https://itch.io/jam/game-off-2026/rate/5414022).

![A hand-drawn view of the walled city and its hilltop citadel](docs/media/city-of-the-dead.webp)

## How to play

1. Drag up to three creatures from the starting graveyard into **Your army**, then choose **Enter the city**.
2. Pick an encounter on the map. Drag your cards into formation, then click **Resolve round** to watch the creatures use their abilities and attack.
3. Spend Resurrection Points (RiP) to drag fallen allies or enemies from the graveyard into empty slots between rounds. Select an ally and choose **Sacrifice** to send it to the graveyard and open a slot.

Every revival adds a MARK. Repeated revivals reduce a creature's attack and health. Surviving creatures and unspent RiP carry over to the next fight.

## Screenshots and gameplay

| Inner city streets | Barracks |
| --- | --- |
| [![Two armies lined up for a battle in the inner city streets](docs/media/inner-city-battle.webp)](docs/media/inner-city-battle.webp) | [![A hit lands on a Grave Hound in the barracks](docs/media/barracks-battle.webp)](docs/media/barracks-battle.webp) |

| Raise a creature | Resolve a round |
| --- | --- |
| [![Gameplay GIF of a creature being dragged from the graveyard into an army slot](docs/media/raising-a-creature.gif)](docs/media/raising-a-creature.gif) | [![Gameplay GIF of creatures attacking and fallen cards going to the graveyard](docs/media/combat.gif)](docs/media/combat.gif) |

## Credits

Gerappa Games · Zahkros, ekaktusz, bartalomew, ricsko, barnanemes, and Bazidoa. Additional voice-over by [callumtai](https://callumtai.itch.io/).

## Developer notes

Import [`project.godot`](project.godot) in **Godot 4.7.2 stable**, then press **F5** and choose **Start**. To skip the main menu while iterating, open [`game_loop.tscn`](game_loop.tscn) and press **F6**. The story opens first. Double-click through it to reach the starting graveyard.

After the project imports, run the gameplay checks with:

```sh
godot --headless --script tools/check_gameplay.gd
```

| Area | Where to work |
| --- | --- |
| Screen flow and encounters | [`game_loop.gd`](game_loop.gd), [`game_loop.tscn`](game_loop.tscn) |
| Combat, resurrection, and run state | [`Gameplay/`](Gameplay) |
| Creature stats, abilities, and portraits | [`Gameplay/Units/`](Gameplay/Units) |
| Cards, battle board, graveyard, and map | [`Scenes/`](Scenes) |
| Art, music, sound effects, and narration | [`assets/`](assets) |

Edit **Enemy Pool** and **Encounters** on the GameLoop node. The pool supplies the starting cards and any random enemies. **Random Enemy Count** adds draws alongside fixed enemies, up to five total. The map previews the same lineup the fight uses. Set **Map Stage**, **Map Lane**, and **Next Lanes** to lay out the route.

<details>
<summary>Battle and asset implementation notes</summary>

- The graveyard and battle screens are Node2D scenes. Battle slots use the `Slot0`–`Slot4` markers under `EnemySlots` and `AllySlots` in [`battle_ground.tscn`](Scenes/BattleGround/battle_ground.tscn).
- A creature's **Art** group sets its portrait, tint, and optional MARK layer. An encounter's **Portrait Gradient** colors spawned enemies. Recruits keep that palette in later fights.
- Each gatekeeper victory adds an empty RiP slot. Defeating an unmarked enemy awards 1 RiP. Defenders retaliate even when the attack kills them. At four MARKs, a creature becomes a stationary 1/1 Poop Warrior.
- Birds try to shift left at the start of each round. They can enter an empty slot or swap with a bug or movable mammal. Doomed Jackdaw can jump over a stationary ally into an empty slot and dies if it cannot shift or land.
- Shifts and blocked shift deaths resolve before faction abilities and attacks. Damage applies on impact. Player creatures recalculate graveyard bonuses each round. Bonus HP absorbs damage first, and temporary stats expire when the encounter ends.
- **Fast Fight** plays battle animations at triple speed. The **Voice** slider controls story narration. Regenerate the synthesized sound effects with `python3 tools/generate_hit_sfx.py`.

</details>

<details>
<summary>Web export and itch.io deployment</summary>

Install the export templates that match Godot 4.7.2 stable. The project uses Compatibility rendering and a single-threaded **Web** preset.

```sh
mkdir -p build/web
godot --headless --editor --import
godot --headless --export-release Web build/web/index.html
python3 -m http.server --directory build/web 8000
```

Open [the local web build](http://localhost:8000/) in your browser.

The [Web export and itch.io deploy workflow](.github/workflows/deploy.yml) builds a downloadable `deckromancy-web` artifact for pull requests. Pushes to `main` also publish to the `html5` channel. To retry a deploy, use **Run workflow** on `main`.

For deployment setup, set [itch.io project 5414022](https://itch.io/game/edit/5414022) to **HTML** and leave **SharedArrayBuffer support** off. Add an [itch.io API key](https://itch.io/user/settings/api-keys) from an account with upload access as the GitHub Actions secret `BUTLER_API_KEY`. After the first upload, confirm the `html5` file is marked playable in the browser.

</details>
