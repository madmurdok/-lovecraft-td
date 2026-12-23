# LT-212: Story mode (draft)

Status: **draft, revision 1** (2026-12-23). Docs only, no implementation tasks yet. Every part is
marked **DECIDED** (the owner said it; quoted) or **OPEN** (options with a recommendation). The
owner's answers to §10 turn OPEN parts into DECIDED in revision 2.

Inputs:

- The owner's story outline of 2026-12-20 (quoted in §0).
- Two directions the owner picked from brainstorm run 2: "Три скупщика и реликвии" and "Автор
  писем — глава культа" (§0).
- Brainstorm reports `.data/lovecraft-td/brainstorm/2026-12-20-lt-212-story-mode-run2.md` (ids
  `H1`-`H8`, `C1`-`C41`) and `2026-12-20-lt-212-story-mode.md` (run 1). Not-picked ideas appear
  below as options, with their brainstorm id in brackets.
- The day phase this builds on: `docs/design/LT-211-base-building.md` (rooms, unlock tree, people,
  rifleman-only start, 20 waves, no day timer). Where the story needs something LT-211 did not
  decide, or decided differently, the part is OPEN and §9 lists the conflict.

Current game facts used here (checked in `data/` and `sim/`):

- One run of 20 waves (`data/waves.json`), no saves, no chapters.
- Relics: 4 kinds in `data/economy.json` (`bone` $5, `amber` $15, `idol` $50, `star_stone` $200,
  rare). Enemies drop them as tokens that fly to the relic counter. They can be **sold by day from
  the first day** (`sell_relics`, whole stack at a fixed price). No other use exists.
- Rifleman tower: $50 plus 2 riflemen (hire $20 each). Starting gold $300 (LT-211 NQ2).
- Allied units exist (`SimAlly`, the Summoning Circle's ghouls), so allied night-gaunts would
  reuse them; they move freely, not on routes.

Out of scope: implementation tasks, code, art, balance numbers beyond rough examples.

## 0. Decisions (owner)

The outline, verbatim (2026-12-20):

> "Итак что я думал: в Инсмут приезжает профессор со своим помощником, потому что ему писал письма
> один из местных и рассказывал про возникновение некоего морского культа. Сюжетно они пытаются
> найти человека который им писал письма, но не успевают до темноты, а ночью из города начинают
> лезть твари. Они убегая от тварей спасаются на маяке куда из зовет смотритель, говоря о том что
> свет маяка отпугивает тварей. Нулевая волна - это скриптованная заставка(возможно в виде комикса)
> где одна из тварей доходит до маяка и смотритель убивает ее из ружья. У твари обнаруживается одна
> из реликвий которая потом отображается в фонде реликвий(счетчике реликвий). Профессор говорит что
> видимо культ набирает силу раз свет не так сильно влияет на врагов и говорит что нужно готовится к
> новой ночи. Смотритель указывает на то что втроем им не справится, надо привлекать новых
> людей-защитников а им надо где-то жить и тренироваться. Сюжетно расчищается первая комната для
> стрелков. (тут идет фаза дня, можно построить одну башню потому что есть 2 людей + начальный запас
> денег ). Потом первая волна очень простая. Сбор реликвий. ( пока реликвии не продаются еще, ибо
> некому ) Дальше днем приходят первые горожане в комнату стрелков и к ночи уже больше ресурсов для
> строительства новых башен. Вторая волна, тоже простая. На третий день к маяку приходят \"добрые
> силы\" ( возможно йитяне, но можно обсудить кто по сеттингу лучше подойдет) и предлагают закупать
> реликвии оставшиеся от набегов тварей. Появляется возможноость зарабатывать деньги с реликвий.
> Собственно дальнейший сюжет планироволось строить на то что: а) днем к нам приходят новые
> люди/странники/добрые силы и у нас открываются возможности к новым комнатам-постройкам и мы
> привлекаем больше людей. Нужно продумать нелинейность - чтобы после 3-4 дня можно было бы разные
> ветки построек развивать, нужно продумать как именно работает игровая механика привлечения
> людей/беженцев и тп и тд."

DECIDED from the outline:

- D-1 Cast and premise: a professor and his assistant come to Innsmouth because a local wrote him
  letters about a new sea cult; they fail to find him before dark, creatures come out of the town,
  the keeper calls them into the lighthouse, "свет маяка отпугивает тварей".
- D-2 Wave 0 is a scripted scene ("скриптованная заставка(возможно в виде комикса)"): one creature
  reaches the lighthouse, the keeper shoots it, it carries the first relic, which then shows in the
  relic counter.
- D-3 Day 1: the professor says the cult is gaining strength; the keeper says three people are not
  enough; the first room for riflemen is cleared as a story beat; the player can build **one
  tower** ("есть 2 людей + начальный запас денег").
- D-4 Night 1 "очень простая", relics collected but **not sold** ("пока реликвии не продаются еще,
  ибо некому").
- D-5 Day 2: the first townsfolk come to the riflemen room, so night 2 has more to build with.
  Night 2 "тоже простая".
- D-6 Day 3: "добрые силы" come and buy relics: relics start earning money from day 3.
- D-7 Later days: new people, wanderers and good forces arrive by day, opening new rooms, which
  draw more people. After day 3-4 the player can grow **different room branches**
  ("нелинейность").

DECIDED from the brainstorm picks (labels verbatim):

- D-8 "Три скупщика и реликвии": three buyers instead of one: a Miskatonic scholar possessed by
  the Yith (pays in blueprints and lore), Zadok Allen's smugglers (pay in recruits), Nodens'
  servants (pay in favour; high favour makes night-gaunts stop attacking and fly for the player).
  The buyer the player courts drives the branch. Each relic is a daily decision: **sell** (gold,
  but feeds a second doom counter that thickens later waves), **bait** (placed on a hex, pulls a
  front toward it) or **ammo** (spent at night as a one-shot special round).
- D-9 "Автор писем — глава культа": the letters were bait; the cult needs the professor. Night
  waves bend toward the room he sleeps in. By day the assistant can go into town after a letter
  clue, at a risk. The final choice is what the professor reveals; the ending is computed from the
  choices accumulated over the campaign.

From LT-211 (approved, not reopened here): rooms are bought by day for gold and open towers and
people; people are the crew reserve, arrive at dawn up to their room's beds, no wage, no losses;
only the rifleman is open at the start; 20 waves; no day timer; "Часть комнат сюжетные, часть сразу
за деньги" (NQ3), with the occult and lore rooms as the story-gating candidates.

## 1. The story in one paragraph

Night 0 is a comic: the professor and the assistant flee to the lighthouse, the keeper kills a
creature, the first relic drops. Days 1-2 teach the base: one rifle tower, then townsfolk. On day 3
the first buyer comes, then the other two over the next days; from here relics are the main
choice (sell, bait, ammo) and the buyer the player feeds opens its branch of rooms and people.
Meanwhile the assistant follows the letters into town; the clues show that the letter writer leads
the cult and wants the professor. The last night is the cult's full assault, and the professor's
final choice, weighed by everything done before (doom, favour, clues), picks the ending.

## 2. Story beat timeline

Recommended options applied where a beat depends on an OPEN part (marked "rec."). Waves follow the
LT-211 §5 curve (one new thing per night).

| day / night | beat | what unlocks |
|---|---|---|
| night 0 | comic: arrival, failed search, flight, keeper's call, the keeper shoots the creature | relic counter, first relic |
| day 1 | professor: "the cult grows stronger"; keeper: "we need people"; riflemen room cleared | rifleman tower; one tower affordable |
| night 1 | wave 1, very easy (land) | relic drops (no sale) |
| day 2 | first townsfolk arrive in the riflemen room | more riflemen; hiring for gold (rec.) |
| night 2 | wave 2, easy (sea front appears) | |
| day 3 | first buyer arrives: the Yith-possessed scholar (rec.) | relic sale for gold; scholar favour |
| day 4 | Zadok's smugglers arrive (rec.); assistant's first trip into town | smuggler favour; relic ammo (rec.) |
| day 5 | Nodens' servants arrive (rec.) | Nodens favour; relic bait (rec.); doom counter visible |
| days 6-10 | branch growth: favour thresholds open each buyer's rooms; letter clues pile up | the branch's rooms and people |
| about day 10 | reveal: the letters were bait, the writer leads the cult (time set by clues, rec.) | professor's room choice starts to matter (rec.) |
| days 11-19 | second half: today's waves 1-10 (LT-211 §5); late visitors; possible rescue of the assistant | rest of the branch; late rooms |
| night 20 | finale: the cult's full assault, then the professor's choice | ending |

## 3. (a) Opening and wave 0

DECIDED: D-1 to D-4.

### A1 OPEN: form of wave 0

1. **Comic panels over the frozen board** (6-10 still panels, click to advance, then the board
   with one relic in the counter). Cheapest; matches the owner's "возможно в виде комикса".
2. **Scripted scene on the board**: the camera follows one creature walking the land path, the
   keeper's shot is an effect, the relic token flies to the counter. Uses game assets; more
   scripting.
3. **Mixed**: panels for the town and the flight, then the last 10 seconds on the board (the
   creature, the shot, the relic flying into the counter), so the counter is taught in the real UI.

Recommended: **3**. The relic counter is a game element; showing the relic fly into it once is the
tutorial for it. Risk: two presentation tools for one scene.

### A2 OPEN: who the "2 people" of day 1 are

The rifle tower needs 2 riflemen. The outline says "есть 2 людей".

1. **The professor and the assistant crew the first tower.** Literal reading. When townsfolk arrive
   on day 2 they take over, freeing the assistant for trips from day 4.
2. **Two riflemen given by the story** (keeper's old friends, or two townsfolk who fled with them).
   The professor and assistant stay out of combat.
3. **The keeper and the assistant**; the professor never fights.

Recommended: **1**. It explains why the assistant is free only from day 4 and keeps the cast small.
Risk: the two story characters look like interchangeable crew in the UI.

### A3 OPEN: the riflemen room versus LT-211's built-in Keeper's quarters

LT-211 has the Keeper's quarters built in from the start, opening the rifleman. The outline has a
riflemen room "cleared" on day 1.

1. **Same room, story presentation**: the Keeper's quarters are the riflemen room; on day 1 a panel
   shows it being cleared. No rule change.
2. **A separate free story room** ("Barracks") cleared on day 1 that gives the riflemen's beds,
   while the Keeper's quarters house only the cast.
3. **The player builds it**: on day 1 the riflemen room is the only room on offer, at a token cost.

Recommended: **1**. No conflict with LT-211, no new room. Risk: none for play; the cleared room
must look different before and after.

### A4 OPEN: starting gold in story mode

LT-211 starts with $300, which buys a rifle tower plus several rooms. The outline says one tower.

1. **Story start $90**: one rifle tower ($50) with the two free crew, plus $40 left (a level-2
   upgrade). Matches "одну башню" exactly; skirmish keeps $300.
2. **Keep $300**, but on day 1 only the rifleman and no room are on offer (rooms arrive with the
   story). Gold carries into day 2.
3. **$150**: one tower and one cheap room or two riflemen hired later.

Recommended: **1**. The outline's one-tower day is a teaching beat; $300 would make it a choice
the player does not yet understand. Risk: the lab must check that night 1-2 are safe with one
tower (LT-211 §5 targets a rifleman-only bot losing 0 of 20 seeds before wave 10).

## 4. (b) People and refugees

DECIDED: D-5, D-7; LT-211 §4 (arrivals at dawn up to beds; no wage; no losses).

### B1 OPEN: how people are attracted after day 2

The owner asked how attracting people works.

1. **LT-211 rule plus scripted visitors.** Each people room adds 1 of its kind per dawn up to its
   beds; story visitors (by day, as panels) bring new kinds and open their rooms; the smugglers pay
   in recruits (D-8). No new system: the buyers already carry the branch.
2. **Dawn queue (H2).** Each dawn 2-3 groups wait at the door with cards ("Gilman fishermen, 3
   harpooners, need a Boathouse within 2 days, bring 1 relic"; "Order defectors, 2 initiates,
   sanity cap -10"); the player admits one and must build its room in time. A daily decision, but a
   second branch driver next to the buyers.
3. **The professor's letters (C5/H8).** Each day the professor writes one letter (to Miskatonic,
   the fishing guild, a priest); that group arrives 2 days later; some letters are intercepted and
   bring an extra enemy group instead.
4. **Beam colour (H1).** At dusk the player sets the lamp's colour; the colour decides which kind
   arrives at dawn and which enemies are drawn or repelled.

Recommended: **1**, with 2 kept for a later revision if playtests show days 6-15 lack decisions.
Risk: option 1 gives no daily people decision of its own; the relic choice must carry the days.

### B2 OPEN: hiring for gold in story mode

LT-211 lets the player hire a kind for gold while its room stands.

1. **From day 2** (when townsfolk arrive), as LT-211. Day 1 has nobody to hire.
2. **Never in story mode**: people come only by arrivals, visitors and smuggler payments, so people
   are scarcer and the smugglers matter more.
3. **From day 4, when the smugglers come**: they open the labour market.

Recommended: **1**. Least rule difference between story and skirmish. Risk: gold buys people, so
the smugglers' recruits are worth only their gold price; their favour rewards must give more
(kinds without a room, §5 C3).

### B3 OPEN: can people be lost

1. **No losses** (LT-211), except story events (the assistant captured, E3).
2. **Losses when the lighthouse is hit**: each creature that reaches the lighthouse kills one man
   of the reserve; people become a second life bar (run 1 C1).
3. **Losses only on story nights** (the reveal, the finale).

Recommended: **1**. Keeps LT-211; the doom counter and the cult's hunt already add pressure. Risk:
no emotional weight on people.

### B4 OPEN: the professor's day action

The assistant's trip into town is decided (D-9). The professor:

1. **Only picks the room he sleeps in** (needed for D-9's "waves bend toward his room", E2).
2. **Plus hypotheses (C12/H5)**: each day he offers 2 theories from the relics collected ("Deep
   Ones fear fire"); the chosen one unlocks its counter rooms and a bonus while it is tested.
3. **Plus letters** (B1 option 3).

Recommended: **1**. The buyers and the assistant already give two daily decisions. Risk: the
professor is passive in play; option 2 is the strongest later addition.

## 5. (c) Buyers and the relic economy

DECIDED: D-4, D-6, D-8.

### C1 OPEN: when the three buyers arrive

1. **One per day: scholar day 3, smugglers day 4, Nodens' servants day 5.** One new thing per day.
2. **All three on day 3.** The choice is open at once; day 3 becomes heavy.
3. **Scholar on day 3; the other two when conditions are met** (smugglers after the first
   Shooting range, Nodens after the first night-gaunt kill).

Recommended: **1**. Keeps the outline's day-3 beat and teaches one buyer at a time. Risk: on days
3-4 the scholar has no rival, so early favour leans to him.

### C2 OPEN: who the first buyer is

The owner: "возможно йитяне, но можно обсудить". The pick D-8 has a Yith-possessed Miskatonic
scholar.

1. **The Yith-possessed scholar** on day 3 (a Miskatonic man whose mind the Great Race swapped).
2. **The Yith openly** (a cone-shaped being through a time window): stranger, harder to draw.
3. **Mi-Go** (fungi from Yuggoth, buy relics for study): canon, but menacing rather than kind.

Recommended: **1**. Human figure, no new creature art, keeps the Yith idea. Risk: "good forces"
read as ambiguous, which suits the setting.

### C3 OPEN: what each buyer pays

The owner decided relics earn money from day 3 (D-6).

1. **Gold always, favour on top.** Every sale pays today's gold price to whichever buyer takes it,
   and adds that buyer's favour. Favour thresholds give its own reward: scholar, room blueprints
   (an occult or lore room without its prerequisite) and letter clues; smugglers, recruits of kinds
   the player has no room for yet (sappers, gunners) and cheaper mundane rooms; Nodens, night-gaunt
   help (C4).
2. **Each buyer its own price list**: the scholar pays gold for idols, the smugglers pay recruits
   for amber, Nodens pays favour for bone; the player sells each kind where it pays best.
3. **Trade-off per sale**: the scholar pays full gold; the smugglers pay half gold plus one
   recruit; Nodens pays no gold, only favour.

Recommended: **1**. Keeps the outline's "money from relics" whole and puts the branch in the
thresholds. Example: favour 3 / 6 / 10 relics sold to one buyer gives its three rewards; a typical
run drops enough relics for about one and a half buyers' full rewards. Risk: if gold is the same
everywhere, the choice is only about rewards; the lab checks that no buyer is always best.

### C4 OPEN: Nodens' favour effect on night-gaunts

The pick says night-gaunts "stop attacking and fly for the player". Allied units exist
(`SimAlly`), so it is feasible.

1. **Two steps**: medium favour, night-gaunts stop spawning in waves; high favour, each night 2-3
   night-gaunts fight for the player (allied units, like the circle's ghouls).
2. **Only stop spawning** (no allies). Cheaper; the flying threat vanishes.
3. **One summoned strike per night**: at high favour the player calls a flight that hits one front
   once.

Recommended: **1**. As the owner picked it. Risk: night-gaunts are the main flyers from wave 9;
the lab checks it does not make the late game trivial.

### C5 OPEN: rivalry between buyers

1. **No rivalry; scarcity decides.** Any relic can go to any buyer; there are too few relics to
   fill all three, so focus is the choice.
2. **Selling to one lowers the other two** a little (H3), so the player commits.
3. **A pledge on day 5**: the player picks a patron; the others still buy, without favour.

Recommended: **1**. Readable, no punishment, mixed builds possible. Risk: a player who spreads
evenly reaches no top reward; the UI must show the thresholds.

### C6 OPEN: the doom counter (selling thickens later waves)

1. **Thresholds**: every $X of relics sold raises doom one step; each step adds one extra enemy
   group to the following nights, announced ("the sea is restless").
2. **Smooth**: each sale adds a small % of enemy HP to the following waves.
3. **Ending only**: doom changes no wave, only the finale and the ending.

Recommended: **1**. Visible and felt; a step can also feed the ending (E4). Example: a step per $150
sold, at most 5 steps. Risk: a doom that is too soft makes selling always right; too hard makes
it always wrong. The lab sets the step.

### C7 OPEN: when bait and ammo become available

The owner only said relics are not sold before day 3.

1. **One new verb per day**: sale day 3, ammo day 4 (the smugglers teach it), bait day 5 (Nodens'
   servants teach it).
2. **All three on day 3**, taught by the first buyer.
3. **Ammo from night 1** (the keeper's old trick), sale day 3, bait day 4: relics have a use before
   the buyers come.

Recommended: **1**. Matches the "one new thing per night" curve. Risk: relics pile up unused on
nights 1-2, which is what the outline describes anyway.

## 6. (d) Branching after day 3-4

DECIDED: D-7 (different room branches after day 3-4), D-8 (the buyer drives the branch); LT-211
NQ3 (some rooms story, some money).

### D1 OPEN: what a branch is

1. **Buyers gate the story rooms, money buys the rest** (fits LT-211 NQ3). Mundane rooms (Boathouse,
   Shooting range, Lamp shed, Powder store, Watch gallery, Gun yard) stay bought with gold. Story
   rooms open through favour: scholar, Library, Tillinghast's laboratory, Observatory; Nodens,
   Sigil room, Shrine (the Elder Sign belongs to the Elder Gods); the smugglers have no rooms but
   bring the mundane branch's people early and cheaper. The Ritual chamber opens with the reveal
   (defectors from the cult, E1).
2. **Each buyer owns a full branch** of rooms, mundane ones too: smugglers, Shooting range ->
   Powder store -> Gun yard; scholar, Library line; Nodens, Sigil line. Clearer branches, but the
   mundane rooms stop being plain gold purchases (against NQ3's "сразу за деньги").
3. **Day gates only** (C34): tiers of the LT-211 tree open on fixed days; buyers only pay. The
   cheapest, no branch identity.

Recommended: **1**. Keeps LT-211 whole. Risk: the smugglers' branch is "faster mundane" rather than
new content.

### D2 OPEN: can one campaign open every branch

1. **Yes in principle, not in practice**: nothing is locked, but relics are scarce, so a typical
   run reaches about one and a half branches' story rooms; replaying gives the others.
2. **At most two of three** buyers' top rewards per campaign (the third stops buying after
   day 12).
3. **Exactly one**, chosen by a pledge (C5 option 3).

Recommended: **1**. Matches C5 option 1. Risk: a strong player opens everything; acceptable.

### D3 OPEN: visitors after day 5

1. **Mixed**: a few fixed story days (the reveal, the finale) plus visitors triggered by state
   (a buyer's favour threshold, a relic kind held, the assistant's clues).
2. **All scripted by day**: simple to write and test, the same every run.
3. **All triggered by state**: every run different, harder to test.

Recommended: **1**. Risk: triggered visitors need the lab's bot to reach each trigger.

### D4 OPEN: extra branch levers (not in v1 unless the owner wants one)

1. **None in v1**; the buyers are the branch.
2. **Keeper's heir (C18/H7)**: around day 10 the wounded keeper passes the light to one of 3 named
   residents (a fisherman: harpoons and the sea front; a gangster: guns and gold; an initiate: the
   occult and sanity); the heir gives a bonus and colours the ending.
3. **Beam colour (H1)** as a dusk choice (see B1 option 4).

Recommended: **1**. Risk: none for v1; option 2 is a good chapter-2 idea.

## 7. (e) The letter writer and the endings

DECIDED: D-9.

### E1 OPEN: when the writer is revealed

1. **Clue-driven with a latest day**: the assistant's trips gather clues; 3 clues reveal him early
   (as soon as day 7); otherwise the reveal comes on day 12.
2. **Fixed mid-campaign** (day 10).
3. **At the finale** only.

Recommended: **1**. Gives the assistant's trips a purpose. Risk: early reveal changes the second
half's text; two variants to write.

### E2 OPEN: how "waves bend toward the professor's room" works

Rooms are inside the lighthouse; the lighthouse has a land path (west) and a sea path (east), and
annexes have a side.

1. **Front weight**: each day the player picks his room; a land annex pulls extra enemies to the
   land front (for example +30 %), a sea annex to the sea front; a floor room inside the tower
   draws more flyers instead. From the reveal on.
2. **Snatchers**: a new kind of cultist in some waves heads for the lighthouse; if one reaches it,
   the professor is wounded (loses his next day action).
3. **Story nights only**: bending happens on the reveal night and the finale.

Recommended: **1**. A daily layout choice from existing systems (fronts, flyers). Risk: the player
may always pick the safest front; the lab checks the choice varies.

### E3 OPEN: the risk of the assistant's trip

1. **Captured, then a rescue night**: a failed trip (for example 1 in 4) means a special night
   where holding a front to dawn frees him; he is never lost for good.
2. **Wounded**: he misses the next 2 days.
3. **Lost for good**: no more trips; changes the ending.

Recommended: **1**. A story event rather than a punishment. Risk: a rescue night is new content.

### E4 OPEN: endings

The ending is computed from accumulated choices (D-9). Brainstorm runs assumed a setting rule
that the Old Ones are only delayed, never defeated; the owner has not said it.

1. **3 final choices x doom high/low = up to 6 short epilogues.** Final choices: the professor
   reveals the truth (the cult gets the ritual, the light holds this time), reveals a false ritual
   (the cult is broken, the professor marked), or burns his notes (the cult loses its prize, the
   town is lost). Low or high doom changes how much survives.
2. **One ending per dominant buyer** (Yith, smugglers, Nodens) plus a fail ending.
3. **One fixed ending** with small text variants.

Recommended: **1**, with every ending a delay, never a victory over the Old Ones. Risk: 6 epilogues
to write (2-4 panels each).

### E5 OPEN: who the letter writer is

1. **A Marsh** (the family that brought the cult to Innsmouth in Lovecraft's story): canon, fits.
2. **An original character** (a respected local, the harbour master).
3. **Someone the player has met** (a townsman who came to the riflemen room on day 2).

Recommended: **1**. Risk: players who know the story may guess early; option 3 is a stronger twist
but needs that character to exist on screen.

## 8. (f) and (g): what persists, and the current single run

### F1 OPEN: campaign shape

1. **One 20-night campaign in 4 acts of 5 nights.** Everything persists (rooms, people, relics,
   gold, favour, doom); an act is a title card and a save point. Uses LT-211's 20 waves as they are.
2. **4 separate chapters** with partial carryover (rooms kept, people and gold reset) and their own
   wave sets.
3. **Shorter chapters dealt from the 20 waves** (run 1 H7), tuned per chapter by the lab, with the
   full run as the finale.

Recommended: **1**. Matches the outline (it counts days and nights) and LT-211's 20 waves. Risk:
one long run of 2-3 hours needs saving, which the game does not have yet.

### F2 OPEN: what happens when the lighthouse falls

1. **Retry from the last dawn** (autosave every dawn).
2. **Retry from the start of the act**.
3. **Fail forward**: the story goes on with a loss (a room destroyed, people gone).

Recommended: **1**. Least frustrating. Risk: a player can retry a night until lucky; fine for a
story mode.

### G1 OPEN: the current single run

1. **Keep it as a separate "Skirmish" mode**, open from the start, as LT-211 v1 (money only, all
   rooms by gold, relics sold from day 1). It stays the lab's control arm.
2. **Unlock it after the story**.
3. **Drop it**; story only.

Recommended: **1**. The lab, the bot and most tests run on it. Risk: two modes to balance.

### G2 OPEN: does Skirmish get the story's relic rules

1. **No**: Skirmish stays LT-211 (sale only, no doom, no buyers).
2. **Relic verbs only** (sell, bait, ammo, doom), one buyer.
3. **All mechanics** without the story text.

Recommended: **1** for v1. Risk: the story's best mechanics are not in the mode most played in
tests; revisit after the story ships.

## 9. Conflicts with LT-211

| LT-211 | story needs | where |
|---|---|---|
| Starting gold $300 | one tower on day 1 | A4 |
| Keeper's quarters built in | a riflemen room "cleared" on day 1 | A3 |
| Relics sold from day 1 | no sale before day 3 | DECIDED D-4 (story only) |
| Hiring with the room from the start | nobody to hire on day 1 | B2 |
| All rooms by gold in v1 (NQ3: story later) | story rooms gated by buyers | D1 |
| No losses | assistant capture | E3 |

## 10. Questions for the owner

Most blocking first. Each line: the question in plain words, the options, the recommendation
first.

- Q1. Campaign shape: one 20-night story with save points every 5 nights, everything kept (rec.) /
  4 separate chapters where rooms carry over but people and gold reset / short chapters cut from
  the 20 waves, with the full 20 as the finale.
- Q2. Keep today's single run as a separate "Skirmish" mode from the start (rec.) / unlock it after
  the story / drop it.
- Q3. What a relic buyer pays: gold for every sale as today, plus "favour" with that buyer that
  unlocks its rewards at 3/6/10 relics (rec.) / each buyer pays for different relic kinds / the
  scholar pays gold, the smugglers half gold plus a recruit, Nodens only favour.
- Q4. What a branch is: the buyers open the occult and lore rooms, ordinary rooms stay bought with
  gold (rec.) / each buyer owns a full line of rooms, ordinary ones too / rooms simply open on
  fixed days.
- Q5. How new people come after day 2: one per day per room up to its beds, plus story visitors
  and the smugglers' recruits (rec.) / each dawn 2-3 groups at the door, pick one and build its room
  within 2 days / the professor writes letters that bring a group 2 days later / the lamp's colour
  each night decides who comes.
- Q6. Selling relics strengthens the enemy: every ~$150 sold adds one extra enemy group to later
  nights, announced (rec.) / each sale adds a little enemy health / it affects only the ending.
- Q7. Rivalry between buyers: none, there are too few relics for all three so focus is the choice
  (rec.) / selling to one lowers the other two / on day 5 the player pledges to one patron.
- Q8. When the three buyers come: one per day on days 3, 4, 5 (rec.) / all on day 3 / the first on
  day 3, the others when the player meets a condition.
- Q9. When relics get their other uses: sale day 3, one-shot ammo day 4, bait day 5 (rec.) / all on
  day 3 / ammo from night 1, before anyone buys.
- Q10. How "the cult hunts the professor" works at night: the player picks his room each day and
  more enemies come at that side of the lighthouse (rec.) / a new kidnapper enemy that wounds him if
  it gets through / only on two story nights.
- Q11. When the letter writer is unmasked: as soon as the assistant finds 3 clues, at latest
  day 12 (rec.) / always on day 10 / only at the finale.
- Q12. Endings: 3 final choices (tell the truth, give a false ritual, burn the notes) each in a
  better and a worse version depending on how much was sold, up to 6 epilogues, all of them only
  delaying the Old Ones (rec.) / one ending per favoured buyer / one fixed ending.
- Q13. What goes wrong on the assistant's trip into town: he can be captured and is freed by
  holding a special night (rec.) / he is wounded and misses 2 days / he can be lost for good.
- Q14. Day 1 money: just enough for one rifle tower, $90 (rec.) / today's $300 but nothing else on
  sale on day 1 / $150.
- Q15. Who mans the first tower on day 1: the professor and the assistant (rec.) / two riflemen who
  fled with them / the keeper and the assistant.
- Q16. The riflemen room: the keeper's own quarters, shown being cleared (rec.) / a separate free
  barracks / a cheap room the player builds on day 1.
- Q17. Wave 0: comic panels, then the last seconds on the game board with the relic flying into the
  counter (rec.) / comic only / a scene played entirely on the board.
- Q18. Hiring people for gold in the story: from day 2 as in the normal game (rec.) / never, people
  only come by themselves or from the smugglers / from day 4 when the smugglers come.
- Q19. Nodens' night-gaunts: medium favour stops them attacking, high favour makes 2-3 fight for
  the player each night (rec.) / they only stop attacking / one called air strike per night.
- Q20. Who the first buyer is: a Miskatonic scholar whose mind the Yith took over (rec.) / the Yith
  themselves through a time window / the Mi-Go, fungi from beyond who study relics.
- Q21. Who the letter writer is: a member of the Marsh family, who brought the cult to Innsmouth
  (rec.) / a new character such as the harbour master / a townsman the player already met on
  day 2.
- Q22. Can one playthrough open every branch: nothing is locked but relics run short, so about one
  and a half branches (rec.) / at most two of three / exactly one.
- Q23. Later visitors: a few fixed story days plus visitors triggered by what the player did (rec.)
  / all on fixed days / all triggered.
- Q24. Can people die: no, only the assistant's capture as a story event (rec.) / each creature
  that reaches the lighthouse kills one / only on story nights.
- Q25. The professor's own daily action: only choosing where he sleeps (rec.) / also picking a
  theory each day that opens matching rooms / also writing letters for help.
- Q26. Losing the lighthouse: retry from the last dawn (rec.) / from the start of the 5-night act /
  the story goes on with a loss.
- Q27. Does Skirmish get the new relic rules: no (rec.) / relic uses and doom only / everything.
- Q28. Extra branch ideas for v1: none (rec.) / the keeper's heir around day 10 / the lamp colour
  each night.
