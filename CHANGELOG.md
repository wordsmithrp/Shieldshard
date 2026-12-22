# Changelog

## 0.23.1

- **Pilgrim's marks are earned by prayer.** Finish the Oath, the Lighting or the Cleansing at any shrine that is active and lit. Standing there no longer counts. Each shrine gives its mark once, and any six complete the pilgrimage. Marks already earned still count.
- A lit shrine offers **Pray here**, and says whether you have its mark.
- **Kills no longer go missing.** An honorable kill was dropped when the shard couldn't tell who fell, when it saw the foe fall before the honor came, or when it came within ten seconds of another. If you were fighting the Horde, a kill with no name now counts for the zones, the road, a shrine held, First Blood and seeking the Grail. Blood Debts, declarations, Worthy Foes and Anathemas still need the name.
- The shard looks harder for the name: your group's targets and the nameplates, not only your own target. It no longer names a target who is still standing.
- `/shard kills` says what became of each of your last honorable kills.
- The Deserter check no longer faults in a fight.

## 0.23.0

**Rites**
- Shrines speak: lore the High Clerist writes in game, shown on a member's first approach each day.
- The Oath is the vigil. The Rite of Lighting (three verses, the Oath, the lamp) replaces the 15-minute wait. Lines unlock 10 seconds apart and end with "May it be so" and the cry.
- The Rite of Cleansing takes two members, and 5 Grace from each. The officers' one-click Reconsecrate is gone.
- Vespers and Compline work the same way, and are kept by finishing the Oath. A bare /kneel no longer counts.
- Call and response, with rites the High Clerist can write.

**War**
- Blood Debts are declared by the fallen, and stand until settled, released or struck.
- Every world PvP kill and every fall is counted by zone, each kill once.
- The Grail's bearer must be Faithful or higher.

**Grace**
- Automatic floors at 80% of rank, wavering, warnings, a month's peace after promotion, and pilgrimage leave.
- Offerings, unlocks and the common chest.

**The Order**
- The Roll of Honor: 27 titles, 12 laurels, and names for the Horde.
- Relics with their own history, road signs, squires, and the Confessor's seal.

**Fixed**
- Two members who broke their word for the same call are both marked, not only the first.
- The Roll opens at once in a large guild.
- A malformed record from another shard is turned away, and can't break a page.

## 0.22.0

Fixes only.

- **The Grail falls.** A bearer slain by the Horde now loses it. The shard failed silently before, so it could never be lost. If the shard didn't see the slayer, naming them within an hour (`/shard debt First Surname`) sends the Grail with them. Deaths in battlegrounds and dungeons don't count.
- **Anathema can be declared again.** The button had been swearing a shrine declaration instead.
- **Faults are no longer hidden.** The shard says once a session when something in it fails; `/shard errors` lists what.
- **Forged records.** A fresh record is taken only from the member it names as its author. A record carrying an officer's authority, passed on by someone else, is taken only from an officer. A new member may wait for an officer to come online before the shrines and offices arrive.
- **Reeve** is the rank between Sworn and Knight (40 Grace). It had been read as Knight-Clerist. Shieldbearer now shows as Reeve.
- **The sponsor menu** lists every member, including the officer using it. Those who can't stand are greyed, with what they lack.
- **Grace floors** hold after an offering, and an offering can't take you below your floor.

## 0.21.0 (first CurseForge release)

- The version number now comes from the .toc, so the About panel and sync report it correctly.
- The shard tells you once when a guildmate carries a newer Shieldshard.
- LICENSE (GPLv3) and this changelog ship with the addon.

## 0.20.0

- The Hospitaller is now the **Confessor**: receives confessions, sets the penance for a confessed breach, absolves anyone whose penance is done, and sets or releases a penitent's standing vow. A Confessor who is not an officer gets a Confessional tab.
- The head of a chapter is now the **Castellan** (the office; the Preceptor rank is unchanged).
- "Castellan" no longer counts as an in-game rank name for Seneschal.

## 0.19.0

- Chapters are **assigned**, not read from your hearthstone. Officers assign any member; a Castellan takes unchaptered members into their own chapter or releases them. Assignments are written in the Book.

## 0.18.0

- The Service Record shows the **promotion checklist** near the top: the next rank, each requirement met or not, and a status (READY, frozen, or how many are met). Officers also see the Grace numbers and a below-rank warning.
- `/shard record [name]` opens a record (your target's, a named member's, or your own).
- The Roll tells officers how many members are ready for promotion.

## 0.17.0

- Lighting or reconsecrating a wayshrine takes the **Oath**: after the vigil, speak the Oath at the shrine, line by line, within 10 minutes.
- The Oath ends with "May it be so." in place of "Amen".
- The new Oath of the Knights of the Road.
- The Chaplain is now the **Inquisitor**.

## 0.16.x

- The Relic is now **the Grail**. Bring it home by slaying the one who took it, or by seeking it: an honorable kill in the zone where it fell and a run of that zone's nearest dungeon.
- Map pins rebuilt.
- The Order's week resets at Monday midnight Eastern, following daylight time.

## 0.15.0

- The High Clerist makes and removes shrines in game.
- The Grail's effects while borne and while lost.

## 0.14.0

- Lighting a shrine by vigil is free; reconsecrating is an offering of 10 Grace.
- Declarations at a consecrated shrine.
- Shrine pins on the world map.

## 0.13.0

- Killing blows and kill credit; sync fixes.

## 0.12.0

- The High Clerist can set a member's Grace floor.

## 0.11.0

- Grace fades over time unless it is kept up.

## 0.10.0

- Standing tiers: Faithful, Steadfast, Exemplary.

## 0.9.0 and earlier

- Vows, penance, Grace, Anathema, Blood Debts, the Book of the Road, shrines, calls and moots, the Service Record and guild sync.
