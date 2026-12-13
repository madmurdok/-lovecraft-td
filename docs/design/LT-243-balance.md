# LT-243 S19: balance lab, lighthouse beam moved to the painted lamp

## Резюме по-русски

Мы сдвинули освещённые клетки маяка на север (луч теперь выходит из нарисованной лампы,
`economy.beam.apex_north_cells` = 3.246 вместо 0). Вопрос: стала ли игра труднее или легче.

Ответ: **не стала, в пределах шума**. 10 стратегий ботов x 20 сезонов на каждую руку (по 200
прогонов), карта и волны как в релизе (spit, 20 волн). Проигрывают все 200 из 200 в обеих руках,
поэтому «проигрыши из 20» ничего не показывают (потолок). Метрика без потолка, средняя достигнутая
волна: **16.7 при новом луче и 16.7 при старом**. По стратегиям разница не больше 0.2 волны
(демолишн 18.1 против 17.9, баттери 17.7 против 17.6, остальные равны), это ниже шума. Здоровье
маяка в конце всегда 0 (все проигрыши), так что оно ничего не добавляет.

Предложение: **ничего не компенсировать, оставить 3.246**. Компенсирующий параметр (дальность или
ширина луча) не проверялся: двигать нечего, а «двойной/половинный» прогон разницы бы не увидел
на фоне шума. Число выбирает владелец.

## Setup

- Commit `9cda39d` (worktree LT-243, dirty: only the new variant file), `tools/balance/balance.py`, 10 strategies, **20 seeds**, 4 jobs, shipped data (`spit` map, 20 waves, flare on).
- Arm `baseline` = shipped data, `apex_north_cells` 3.246. Arm `lt243_apex0` (`tools/balance/variants/lt243_apex0.json`) = same data with `apex_north_cells` 0 (the old beam). One variant file, no bot or wave changes.
- Dry run first (1 seed, `light`, both arms): both ran, 48.6 s real.
- Machine: start `13:50 load averages 74.53 46.69 91.35` (shared, LT-244 lab running), end `14:44 load averages 8.52 25.80 35.75`. `/usr/bin/time -p`: real 3230 s, user 8396 s, sys 64 s (user/real 2.6 over 4 jobs; s/run 32.5 baseline vs 27.9 apex0, a load effect, not comparable).
- Raw output: `~/Projects/ClaudeProjects/.data/lovecraft-td/LT-243/run1/` (report.md, work/logs, time.txt, uptime_*.txt).

## Results (losses of 20 / mean wave reached / lighthouse HP left)

Losses were 20/20 and HP left 0.0 for every row in both arms, so only the wave column discriminates.

| strategy | s=3.246 (shipped) wave | s=0 (old) wave |
|---|---|---|
| mundane | 17.6 | 17.6 |
| occult | 17.0 | 17.0 |
| mixed | 17.0 | 17.0 |
| madness | 14.8 | 14.8 |
| demolition | 18.1 | 17.9 |
| battery | 17.7 | 17.6 |
| resonator | 17.0 | 17.0 |
| gate | 15.1 | 15.1 |
| circle | 15.9 | 15.9 |
| light | 17.1 | 17.1 |
| **all (200 runs)** | **16.7 (median 17)** | **16.7 (median 17)** |
| losses of 200 | 200 | 200 |
| lighthouse HP left | 0.0 | 0.0 |
| uptime | see Setup | see Setup |

Other signals are equal too: sim `TOWER_LIT` per run within a few percent, lit-rift share 2% in both (only `light`, 22%), centre-kill share 4% in both, leaks per run equal within noise.

## Conclusion

The moved light does not change difficulty (mean wave 16.7 vs 16.7, difference far below noise). No compensation was tested because none is needed; the shipped 3.246 stands (fixed by the art's lamp height).
