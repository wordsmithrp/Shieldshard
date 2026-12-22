# Shieldshard

The guild addon of the Knights of the Road, built to the Rule of Saint Mara. In character, it is the Shieldshard: a fragment of Saint Mara's broken shield that bears witness to vows. Out of character, it records vows, penance, Grace, Anathema, Blood Debts and the Book of the Road, and shares them with every guildmate who has it installed.

Open it with the shield button on the minimap, or type `/shard` (also `/kotr`).

## My Shard

Your rank, offices and standing, plus what you still need for the next rank and the next standing. Officers also see the Grace number.

- **Take a vow:** pick one of the nine vows and a length (1, 3, 7 or 14 days).
- **Confess:** confess a broken vow for the lighter penance. What you say goes to the Confessor alone, by whisper from your shard to theirs. The record every shard holds says only that you confessed, and the Book, "A penitent was heard." If the Confessor is offline your words wait with you.
- **Pilgrimage:** one to four weeks away, with no reason asked. Your Grace doesn't fade and those weeks don't count against your standing. It ends on its date, when you press **I have returned**, or when you next earn Grace. One every three months; an officer can grant another, or enter one for you.
- **Give a Token of Favor:** one a week, to any brother or sister.
- **Click a vow** to give your account of a doubtful case, confess it, or mark your penance done.

## How the shard bears witness

| Vow | What the shard does |
|---|---|
| Mercy | A grey-level player you slay becomes a case for the Inquisitor. The shard can't see who struck first, because Forever locks the combat log. If the foe was seen targeting you or a guildmate, it counts as self-defense and no case is opened. Every Sworn member is bound by Mercy through the Oath, whether or not they took the vow. |
| The Road | Closes the flight map for you. Taking a flight breaks the vow. |
| The Tabard | Gives you a minute to put the Guild Tabard back on, then breaks the vow. |
| Temperance | "Drunk" or worse breaks it; tipsy is forgiven. |
| Silence | Speaking in /say or /yell breaks it. The shard only checks who spoke, never what was said. |
| The Shield | After a fight in which a guildmate fell near you, the shard asks whether you stood. You answer on your honor. |
| Poverty | Closes the auction house for you. |
| Humility | Mounting breaks it. Flights don't count. |
| Vigilance | Logging out while not rested breaks it, judged at your next login. A /reload doesn't count. |

A vow kept to its end earns Grace. A broken vow darkens the shard (you become Penitent and promotion freezes) until a judge sets penance, you do it, and they absolve you. A doubtful case doesn't darken the shard until it's ruled broken.

A broken vow costs 10 Grace until you are absolved. Absolution lifts that, but a small mark stays for good: 1 Grace if you confessed, 3 if the shard caught it. Penance restores your standing; it never pays, so breaking a vow and doing penance never leaves you ahead of someone who never broke one. Breaking the same vow again within a month costs double.

## The week

The Order's week runs from **Monday midnight Eastern** (it follows daylight time), for every weekly cap, good week and ledger.

## Grace fades

Grace is kept, not banked. A deed counts in full for four weeks, then loses a tenth of what's left each week after.

| Age of the deed | Worth |
|---|---|
| Under 4 weeks | 100% |
| 2 months | about 60% |
| 3 months | about 40% |
| 6 months | about 10% |

Someone who earns about 10 Grace a week settles around 130. Someone who stops falls back toward nothing. The marks a broken vow leaves never fade, and a broken vow still counts against you in full until you're absolved.

Ranks, standing and privileges (lighting shrines, carrying the Grail, sponsoring) all look at Grace as it stands now. Your record keeps every point you ever earned, and officers see both numbers. When a member's Grace fades below what their rank asks, the shard says so, and the Roll marks them "below rank" for officers. It never takes a rank away; that's the officers' call.

**Floors.** Grace fades no lower than 80% of what your rank asks (12 for Sworn, 32 for Reeve, 64 for Knight and officers), and what you earn afterwards is added on top. The High Clerist can set a higher floor for anyone, from their service record or with `/shard floor 40 First Surname`. A floor never gives Grace that wasn't earned, and sins still count below it.

**Wavering.** Below your rank's number you keep your rank, but can't spend Grace, stand sponsor or bear the Grail until you climb back. The shard warns you about two weeks before, and My Shard shows how long you have. No one wavers in their first four weeks at a new rank.

## What Grace buys

Offerings and unlocks are on **The Order** tab. You can only give what is above what your rank keeps. Absolution is never for sale, and no one hands Grace to another.

| Offering | Grace | |
|---|---|---|
| Shrine intention | 5 | Your words at a shrine for a week |
| Surety | 5 | Vouch for a penitent; returned when they are absolved |
| The Hunt | 10 | Every shard cries out for a day when that foe is seen |
| Endow a feast | 10 | Everyone credited with coming earns 1 more |
| Make an epithet your own | 15 | "the Lamplighter of Menethil" |
| Bounty | 1 to 5 | On a Blood Debt; whoever pays it collects, 15 at most. Returned if the debt is released |
| The common chest | any | Toward a goal the High Clerist sets. It never fades |

These need Grace but don't spend it: leading rites (25), signs that last three days (30), offering a verse (50), a squire (75), proposing a question for the Moot (100). Officers have them all.

## Standing

Standing is earned in good weeks, not good nights. A good week is one with 8 or more Grace after sins, and the window always includes the current week.

| Standing | What it takes |
|---|---|
| Penitent | Under penance for a broken vow. Overrides everything else until you are absolved. |
| In good standing | Everyone else. |
| Faithful | 2 good weeks out of the last 4. |
| Steadfast | 5 good weeks out of the last 6, 50 Grace in all, and Grace in at least 2 kinds (war, service, devotion, fellowship, vows) in those weeks. |
| Exemplary | 7 good weeks out of the last 8, 100 Grace in all, Grace in at least 3 kinds in those weeks, and no vow broken or absolved in the last 8 weeks. |

One great night of keeping the road counts as one good week, so it can't make anyone Exemplary. Standing also falls again when the weeks stop. My Shard shows what you still need for the next standing.

## The Book of the Road

Lists the Anathemas, this week's Blood Debts and the chronicle.

- **Anathema:** only the High Clerist declares or lifts one, against a player or a whole guild. You get an alert with a horn when one comes into view, the sighting goes to the guild, and their tooltip shows it. Slaying one earns Grace.
- **Blood Debt:** when the Horde slays you in the open world, the shard names your slayer and offers **Declare a Blood Debt**. Nothing is written unless you press it, and you have a day to decide. If the shard couldn't tell who it was, name them: `/shard debt First Surname`. A debt stands until it is **settled** (one kill pays one debt, the oldest first), **released** by the Confessor when you ask to lay it down, or **struck** by the Inquisitor as false. After a month it is an Old Debt.
- **The road this week:** every honorable kill in the open world and every fall to the Horde, by zone. A kill several of you shared counts once.

## Wayshrines

The eleven shrines from the Rule. Each one needs placing once: an officer stands on the spot in game, clicks the shrine in this tab and presses **Place it here**. The High Clerist then makes the season's four to six shrines active.

- **New shrines:** the High Clerist presses **New shrine**, names it, and it's made where they stand, active at once. Officers can move it later, but only the High Clerist makes or takes down shrines.
- **Taking one down:** the High Clerist presses **Take down** in a shrine's window. A shrine made in game is gone for good; one of the Rule's is only set aside, and comes back with **New shrine** and its exact name.

- **Its lore:** the first time you come near an active shrine each day, it speaks: the lore the High Clerist wrote for it, the intentions set there, and a button to begin its rite.
- **The Rite of Lighting:** one member, 19 presses, about three minutes: the shrine's three verses, the Oath, the lamp, "May it be so," and "For the Knights of the Road!" in a yell. Each line unlocks 10 seconds after the last (5 for the Grail's bearer). The shrine lights on the cry, and fades after a week.
- **Desecration:** a member slain by the Horde at an active shrine desecrates it, and the guild is alerted.
- **The Rite of Cleansing:** it takes two. The leader begins, and everyone near with the shard is asked to stand as second. They trade 24 lines in about four minutes, and each gives 5 Grace.
- Leaving the shrine or dying breaks a rite. A fight hides the window and keeps your place. Under the Vow of Silence every line is an emote.
- **Writing for them:** the High Clerist clicks a shrine for **Write lore** and **Write verses**.
- **On the map:** the season's shrines show on the world map: gold when lit, grey when dark, red when desecrated. Officers also see resting shrines, faintly. Hover for the state; with TomTom installed, click for a waypoint. If none show, open the map and type `/shard pins`: it says what the shard sees.

## Declarations

Standing at a consecrated shrine (active and not desecrated), press **Declare** on the Shrines tab, or type `/shard declare`. You swear before the Order that an honorable foe will fall by your hand within 30 minutes, and every guildmate's shard hears it.

- **Kept:** an honorable kill by your hand, or of a foe you were fighting, within the 30 minutes. It's written in the Book, witnessed by the Order, earns 2 Grace (twice a week at most), and stands as a witnessed kill: a Pilgrim's First Blood drawn this way names the Order as witness.
- **Unfulfilled:** when the 30 minutes pass, the declaration fails and you can't declare again until the next day.

## Worthy Foes and the Grail

Officers manage both through **Officer actions** in the Book of the Road.

- **Worthy Foes:** officers enter names on the Roll of Worthy Foes or strike them from it. Defeating a Worthy Foe earns Grace and shows "Worthy Foe" on their tooltip.
- **The Grail:** officers and the Grail-Keeper give it to a bearer with 40 Grace who is Faithful or higher.
  - **Bearing it:** each hour carried in the open world (not in an instance, a city or an inn) earns the bearer 1 Grace, three times a week at most. For the bearer, the lines of the Rite of Lighting come twice as fast.
  - **Losing it:** if the Horde slays the bearer in the open world, the Grail is lost to the slayer (if the shard didn't see who, name them within an hour with `/shard debt First Surname`), and the whole Order suffers until it's home: every deed's Grace counts half, every shrine goes dark and none can be lit, and no one may declare. The whole guild is alerted, at every login too, and the slayer's tooltip and sightings say they carry it.
  - **Recovering it:** two ways.
    - **Slay the taker:** whoever slays them (by their hand, or in that fight) brings it home.
    - **Seek it where it fell:** the Order needs both an honorable kill in the zone where it fell and a run of that zone's nearest dungeon (20 minutes inside), done by any members. The Book shows which parts are done and the dungeon to run, and the world map marks where it fell. Each part earns its doer 2 Grace; whoever finishes the second brings it home. The nearest dungeon for each zone is in `R.GRAIL_DUNGEON` in Rules.lua.
    - Either way, whoever brings it home earns 5 Grace, in full. Shrines lit before the loss stay dark; they must be relit. Deeds done while it was lost keep their half value, and the record says why.

## Musters & Moots

This replaces Truesilver Holdfast's alerts and moots. Officers, the Marshal of the Road and the Herald press **Sound the bell** and choose a call:

- **The Muster:** call the Order to ride.
- **Vigil Night:** a standing vigil at a shrine.
- **A Feast or Mass:** a feast, Mass or rite.
- **News of the Order:** word for every member.

Only the High Clerist or the Seneschal can **Call the Moot**.

Everyone with the shard gets a raid-warning banner, church bells, and a flash of the game icon on the taskbar. Calls that need an answer also bring up a popup asking whether you'll come. Calls are shared records, so someone who logs in within 15 minutes of a call is still asked.

Click a call to see who's coming. Officers, and a chapter's Castellan for that chapter's own calls, then press **Credit attendance**: anyone who answered yes or is in your group starts ticked. Everyone ticked earns that call's Grace, and a call can only be credited once.

## Witnessing

Shards call to one another. The shard notices these deeds on its own:

- **First Blood:** a Pilgrim's first honorable kill with the shard installed. It counts toward Companion and is written in the Book, naming any guildmates nearby as witnesses.
- **Raising the fallen:** a resurrection spell on a guildmate earns Grace.
- **Riding with lower-level members:** every 30 minutes grouped with a guildmate five or more levels below you earns Grace.
- **Defending a traveller:** slaying a Horde player who was targeting any Alliance player outside the Order earns Grace.

Guildmates' tooltips also show their rank and standing.

## Deeds the shard notices on its own

Each of these earns Grace with no officer involved, within the weekly caps in `Rules.lua`. Once a deed reaches its cap for the week, the shard stops writing it down, so the record stays readable. Blood Debts are the exception: their entry is also what marks the debt settled.

**In war**
- **Yielding:** a Horde player kneels or surrenders before you (`/kneel` or `/surrender` at you). If they're still alive two minutes later, you spared them; this counts once per foe per day. If you kill them inside those two minutes, it goes to the Inquisitor as "the Code (Yielding)".
- **Holding a shrine:** an honorable kill at an active wayshrine.
- **Outnumbered:** an honorable kill while the shard counts more Horde nearby than guildmates with you.
- **Keeping the road:** honorable kills in the Wetlands, Arathi, Hillsbrad, Alterac or the Western Plaguelands. The week's count per zone appears in the Book and in the Discord text as "The Road Held".

**In service**
- **Healing or blessing travellers:** a heal or buff on an Alliance player outside the Order. This counts once an hour per traveller.
- **Equipping a Pilgrim:** a trade where you give a Pilgrim or Companion items or gold and get nothing back.

**In devotion**
- **Tithing:** gold mailed to whoever holds the Almoner office.
- **The hours of prayer:** the Oath spoken to its end during Vespers (18:00) or Compline (21:00) server time, at a wayshrine, the Cathedral, the Hall of Mysteries, Northshire Abbey or Light's Hope.

**In fellowship**
- **Attendance:** 30 minutes after an officer's muster, Vigil Night or feast, the caller's shard credits everyone grouped with them or in their zone. A roll call closed within six hours of a moot credits the moot to everyone present. The **Credit attendance** button still works when the caller isn't an officer or was offline.

## Rites

At Vespers (18:00) and Compline (21:00), server time, the church bells ring and a window opens on the Oath: kneel, twelve lines, "May it be so," and the cry, one press each and 10 seconds apart. Finishing it at a wayshrine or holy place keeps the hour. `/shard pray` opens it any time.

The game lets an addon speak aloud in the world only on the player's own press, so every line is a press and no one speaks for another.

**Call and response** (The Order tab): lead a rite and everyone near with the shard is asked to answer. You call, their button lights with the response, and your next call unlocks after 10 seconds whether or not all have answered. The Book names who led and who answered. The High Clerist writes new rites in game, one call to a line: `Who holds the road? / We hold it!`

## Relics and road signs

- **Relics:** an officer enters one in the Order's keeping, or a member leaves one to the Order. Each keeps its history for good: every bearer, their deeds with it, and a scar for each time they fell. A relic is never lost to the Horde. Its bearer can pass it on, with a word for the next.
- **Road signs:** `/shard sign Horde at the bridge` leaves a note where you stand. Guildmates see it when they come near. It fades after a day.

## Sounds

Church bells for calls and Blood Debts, the Spirit Healer's ghostly sound when a vow breaks, and holy spell sounds for vows kept, absolution and lit shrines. The shard tries the naaru's sound first; Forever may not have it, since naaru arrived with The Burning Crusade. If a sound file is missing, the shard tries the next one. `/shard sounds` (or **Hear the sounds** in Settings) plays each one. The file IDs are in `Rules.lua`.

## Discord

**Copy for Discord** in the Book of the Road gives you the week as formatted text: Grail, Anathema, shrines and chronicle. Press Ctrl+C and paste it into Discord. This replaces Holdfast's bridge script.

## The Service Record

My Shard and each member's record on the Roll now show the following.

- **Chapter:** assigned, not chosen. An officer sets it with **Chapter** in the member's Service Record. A Castellan can take an unchaptered member into their own chapter, or release one from it; moving a member between chapters is the officers'. Every assignment is written in the Book. Until assigned, a member is Unchaptered. The chapters are the Menethil Chapter (Lordaeron), the Anvilmar Chapter (Khaz Modan), the Mother Chapter (Stormwind) and the Missionary Chapter (Kalimdor).
- **Castellans:** the High Clerist appoints one per chapter, under Settings, **Appoint to an office**. A Castellan can sound the bell for their own chapter: a muster, a Vigil Night, a feast or news that reaches only that chapter's members. Officers can call either the whole Order or a single chapter.
- **The Roll's chapter button:** cycles through the whole Order, each chapter (showing its Castellan and headcount) and the unchaptered.
- **Bonds:** the **Bonds** button on My Shard.
  - **Shield-sibling:** the bond holds once both of you name each other. Coming through a fight that had an honorable kill, with your shield-sibling alive beside you, earns Grace.
  - **Sponsor:** a member with 15 Grace who isn't under penance can stand sponsor for an unsponsored Pilgrim. Officers can also assign one with **Assign a sponsor** in a Pilgrim's Service Record. When that Pilgrim rises in rank, the sponsor earns Grace.
- **Epithets:** officers award them from a member's record ("the Unbroken"). The rest are on the Roll of Honor.
- **Pilgrim's marks:** earned by praying at a shrine that is active and lit: press **Pray here** when the shrine speaks, or finish the Oath, the Lighting or the Cleansing there. Any shrine will do, but each gives its mark only once. Each mark earns Grace, and six complete the marks needed for Knight-Clerist. Marks already earned still count.

## The High Clerist's calls

Officers press **Preside** on the Musters & Moots tab. Members answer by targeting the officer presiding, and a popup appears. The presider gets a small window that fills in as members answer.

- **Roll call:** members answer "Present". When the call closes, the Book records everyone who answered.
- **Vote:** a question with up to six choices. Only Sworn members and above are counted. When the vote closes, the tally and whatever carried go in the Book.
- **The Oath:** shows the Oath from the Rule. Companions swear it; Sworn members and above renew it. The presider confirms each oath, which records the Oath rite. Everyone who answered is written in the Book as a witness.

A call closes itself after three hours.

## Service Record

Press **My record** on My Shard, click a name on the Roll, or type `/shard record` (your target's record, a named member's, or your own). Your own full record is visible to you and to the officers.

**Promotion** sits near the top of the full record: the next rank, a checklist of what it needs ([x] met, [ ] not yet), and a status line (READY, frozen while under penance, or how many of the requirements are met). Officers also see the Grace numbers and a below-rank warning. On the Roll, officers see how many members are ready for promotion.

The full record also shows:

- vows
- rites, with dates
- First Blood, with its witnesses
- pilgrim's marks
- the date you last swore or renewed the Oath
- every deed, with any note and who recorded it (officers also see the Grace each one was worth)

Other members see only your rank, standing, chapter, bonds, epithets and offices, as the Rule promises.

## The Roll of Honor

Honor only: nothing here earns Grace or opens a door.

- **Titles** go to whoever leads in a deed this season, and the Order hears when one changes hands. A tie leaves it where it was. Boards show the season, the month and all time, and past holders are kept.
- **Laurels** are earned once and kept.
- **Wry titles** (the Often-Buried, the Tardy) count only those who ask for them, under **My titles**.
- **The Horde** get names too, from what they do to the Order: the Bridge Troll, the Butcher of Hillsbrad, Gorm's Shadow. They show on tooltips for the guild alone. Officers can rename or strike them.
- Deeds are counted in full here, past the weekly Grace cap.

## The Roll

Every member's rank, standing, vows held and whether they're ready for the next rank. Who is on pilgrimage, and until when. Click a name to see their service record. Officers also see who is wavering, each member's last good week, and the Grace ledger there, and can record deeds and sins and mark rites passed.

## Inquisitor

Shown to officers and the Inquisitor. It lists cases waiting for a ruling. Rule a case broken (with a penance) or clear it, and absolve members who say their penance is done.


## Confessional

Shown to the Confessor (an office the High Clerist appoints). The Confessor receives confessions and guides the penitent: they set the penance for a confessed breach (the lighter penance), absolve anyone whose penance is done, and set or release a penitent's standing vow with **Penitent's vow** in their Service Record. Cases the shard saw, and doubts, stay with the Inquisitor and the officers. Officers and the Inquisitor see these too, on the Inquisitor tab. A Confessor's rulings are accepted only by shards on 0.20.0 or later.
## Settings

Alert and tooltip toggles, plus the minimap button. The High Clerist also appoints to offices here. An Inquisitor may judge cases. A Confessor hears confessions (see Confessional).

## Ranks

The shard reads the in-game rank names. The guild master is always the High Clerist. It recognizes both the Rule's names and the older ones:

- Pilgrim (Wayfarer)
- Companion (Fellow)
- Sworn
- Reeve (Shieldbearer, Huscarl)
- Knight-Clerist (Knight)
- Banneret (Banner Knight)
- Preceptor (Warden)
- Seneschal
- High Clerist (Lord Preceptor)
- Confrater

Officers are Banneret and up.

## The High Clerist's grant

The High Clerist can grant Grace directly, to anyone including themselves. Type `/shard grant 100 [First Surname]` (no name means yourself), or press **Grant Grace** on a member's record. A negative amount takes Grace back.

Grants are never capped, can be up to 500 either way, and show in the ledger as "Granted by the High Clerist". Every guildmate's addon refuses a grant from anyone else.

## Tuning

Every point value, weekly cap, rank threshold, vow and penance is in `Rules.lua`. Grace is recalculated from the record each time, so changing the table re-weighs everyone's history.

## What the shard catches on its own

Most of these go before the Inquisitor as a case, like Mercy. Only a ruling darkens the shard, and you can give your account.

- **Corpse camping:** slaying the same Horde player three times or more in fifteen minutes. Not in battlegrounds.
- **Holy ground:** an honorable kill at Light's Hope Chapel when the foe wasn't seen striking first.
- **Abandoning a brother or sister:** a grouped guildmate dies near you, you never join the fight, and no one raises them within three minutes.
- **Deserting:** leaving a group of guildmates in a dungeon or raid in the middle of a fight, or taking the Deserter mark in a battleground. A disconnect doesn't count; you stay in the group.

Two small marks the shard writes itself, 1 Grace each:

- **The Spirit Healer:** taking it while a grouped priest, paladin or shaman of the Order was alive and near when you fell. Not in battlegrounds.
- **Breaking your word:** answering "I ride" or "I will attend", then not being among those credited.

When the Horde slays an Alliance traveller near you while you hold back, the banner tells you, and nothing is recorded.

## Penitents

A warlock, or any member whose craft is suspect to the Church, keeps one standing vow of the Inquisitor's choosing until made Knight-Clerist (Rule, Section III). The Inquisitor or an officer sets it with **Penitent's vow** in the member's Service Record. The member's shard takes the vow up, takes it up again after absolution, and lets it go at the Accolade.

## Keeping the record small

- **Monthly ledgers:** about four weeks after a month ends, the High Clerist's shard rolls each member's deeds for that month into one ledger line ("November 2026: 34 Grace; war 12, service 8, devotion 6"). Every shard then lets the single deeds go. Grace totals and epithet counts don't change. Vows are kept as they are.
- **The Book** keeps about six months in game. Older history lives in the Discord posts. Relics keep theirs for good. Calls and answers are let go after three months.
- **Sync week by week:** guildmates compare their records one week at a time and trade only the weeks that differ, in pieces small enough for the game's message limits.
- **Grace is cached:** worked out once and reused until a record that bears on it changes.

## Kills and credit

Forever tells your shard when you land a killing blow, and on whom. That's the shard's proof that a kill was by your hand. The honorable kill that comes with it (within a couple of seconds) says it was honorable; a killing blow with none, on a foe the shard saw was grey, goes to the Vow of Mercy as before.

Forever also gives the honorable kill to every player near a kill, so an honorable kill alone proves nothing. The shard credits a Blood Debt, an Anathema, a Worthy Foe or the Grail to you when:

- you landed the killing blow, or
- you were in that fight: the foe was your target, or was targeting you, in the last 20 seconds.

When the shard can't tell who fell, but you were fighting a Horde player in the last 20 seconds, the honorable kill still counts for everything that needs no name: the zone's tally, the road, a shrine held, being outnumbered, First Blood and seeking the Grail. A Blood Debt, a declaration, a Worthy Foe or an Anathema needs the name. When guildmates share an unnamed kill, the Order counts it once.

Standing nearby while someone else does the work earns nothing. To credit killing blows only, set `R.KILL_CREDIT = "blow"` in Rules.lua. `/shard kills` counts your killing blows and the kills you were only near, and says what became of each of your last honorable kills.

## Sync

Your shard shares records with the guild through guild addon messages, and catches up by whisper. Forever can quietly drop a player's guild messages when they send too many, while telling the addon they went through. So the shard keeps guild messages slow (a burst of 5, then one every 6 seconds) and checks that each one comes back from the server, as guild messages do to their sender. If three in a row don't come back, it tells you, and sends one a minute until they do. `/shard sync` shows the state.

## Honest limits

The shard is a witness, not a judge. Anyone determined to cheat can edit their own saved data. Every guildmate checks incoming records against the author's rank: members can't write rulings, deeds or Anathemas. A fresh record must come from the author it names, and one carrying an officer's authority is passed on only by officers. When a member's shard passes on another member's own record, only the author's rank can be checked. A member's own vows and kills, though, come from that member's own computer.

## Installing

Install from CurseForge, or put the `Shieldshard` folder in `World of Warcraft\_forever_\Interface\AddOns`. Everyone in the guild should run the same version: older shards still sync, but they don't know the newer records (assigned chapters, the Confessor's rulings, the Oath at the shrines) and won't accept them. The shard tells you when a guildmate carries a newer version. See CHANGELOG.md for what changed.

## Credits

Kill detection is ported from Ironforged by Firebird Bronze, used with permission. Some shared plumbing (event and roster helpers, addon-message chunking, the serializer and the minimap button) is adapted from Ironforged too. Everything else is Shieldshard's own. When the game doesn't name the victim in chat, the shard can still notice a kill two ways: by seeing a Horde player die on your target or a nameplate, and by your honorable-kill count going up. `/shard kills` shows how each of your last kills was noticed.

## License

Shieldshard is released under the GNU General Public License v3.0. See LICENSE.
