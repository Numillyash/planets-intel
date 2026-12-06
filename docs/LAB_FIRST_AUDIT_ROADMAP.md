# Архитектурный аудит и стратегия Lab-first — 2026-12-06

## Решение владельца проекта

Конечная цель — самостоятельный совместимый с оригинальной игровой механикой сервер Planets, который владелец может хостить сам. planets-lab — будущий authoritative backend/Host; planets-intel — будущий frontend/аналитический клиент. Сейчас IntelBoard намеренно является самостоятельным приложением с собственным backend: он нужен для текущих игр до готовности Lab. Два репозитория сохраняются. Объединение вычислительных реализаций и переход к общему серверному инструменту — после завершения основного исследования Lab и его консолидации, а не предварительное условие дальнейшего исследования. Это корректирует приоритеты аудита 2026-12-05, не отменяя его находок.

## Порядок работ

1. **NOW / Lab:** продолжать реконструкцию механик и host order, закрывать пробелы по существующей roadmap, интегрировать доказанные правила в фазовый HostEngine. Не останавливать работу ради масштабного рефакторинга. Добавлять разнообразные диагностические сценарии и тесты по необходимости. Локальная очистка допустима, когда помогает исследованию, устраняет дефект или предотвращает потерю доказательств.
2. **Lab stabilization:** после достаточного функционального покрытия — консолидация исследовательского инструментария, corpus API, механик и интегрированного Host; воспроизводимые сборки, единые контракты, независимые тесты. Не устанавливать произвольный процент готовности.
3. **Integration:** версия чистого rule API и серверный API, общие parity/contract fixtures, миграция IntelBoard с временного собственного backend на Lab постепенно. Не добавлять третий репозиторий без необходимости. Не переносить экспериментальные правила в production без квалификации.
4. **Frontend:** после готовности Lab — полноценный рефакторинг IntelBoard, нормализация данных, UI, карта и самостоятельное хостирование. До этого IntelBoard получает точечные исправления критической корректности, безопасности и блокирующих пользователя проблем.
5. **Self-host acceptance:** полноценная игровая сессия на собственном сервере; определенный scope rulesets, авторизация, player-scoped observations, прием/валидация приказов, хранение состояния, планирование Host, replay, резервное копирование, сравнение с независимыми эталонами. Совпадение с оригиналом — цель, а не уже доказанный факт.

## Реестр аудита (проверенные снимки)

Intel main e4132292b99d1c2786f0713b4922078a98feed3d, Lab main 2da6fa93553bc7d8eaf1011e805224637afd15fd. Статический выборочный аудит; CI на этих SHA был успешен, самостоятельный полный прогон и prod profiling не выполнены. P0/P1/P2 ниже — технический риск, не очередность разработки.

| ID | Риск | Этап | Находка и требование |
|---|---|---|---|
| R-001 | P0 | Integration | Classic VCR: Intel backend/app/services/vcr_replay.py и Lab src/planets_lab/rules/combat/classic.py идентичны (802 строки, blob fdd5afd3a86608c3ef0af3b8e7966a98e2bdc911). Это намеренный временный fork. Канонический Lab rule API, версионированное подключение; до миграции фиксировать изменения и проверять parity, не блокировать Lab. |
| R-002 | P0 | Intel maintenance / Integration | movement_prediction_runtime.py:1094 и unified_runtime.py:225 подменяют глобальные функции; battle_simulator_runtime.py делает то же. Явная композиция, тесты порядка импортов и изоляции запросов, без массовой переделки сейчас. |
| R-003 | P0 | Intel maintenance / Frontend | loadout_inference.py:103, threat_analysis.py:111, vcr_threat_subject.py — разные VCR identity predicates. Общий resolver: game, entity type, id, hull, owner, temporal lifecycle, capture/reuse; тесты конфликтов. |
| R-004 | P0 | Lab contracts / Integration / Frontend | EvidenceValue: known zero vs unknown, historical, inferred, hypothetical, conflicting, provenance, turn, assumptions; отсутствующие hull slots превращаются в 0 в loadout_inference.py:318; разная обработка bool settings. Не считать неполные каталоги достоверными. |
| R-005 | P1 | Lab stabilization / Intel maintenance | Intel requirements.txt без версий, npm install и нет lockfile на проверенном SHA; reproducible dependency locks, CI/Docker installs. Lab закрепить транзитивные зависимости/окружение. |
| R-006 | P1 | Integration | movement_fuel_use в двух репах: Intel truncates max_distance_per_turn, Lab контракт int. На штатных int совпадает; согласовать входы и округления; общие fuel/mass/movement/economy rules. |
| R-007 | P1 | Lab stabilization | corpus_db.py, typed/compact и multi-варианты (~218 KB), private helper imports, повтор fingerprint. Общие storage contracts, schema codecs, archive read/write/parity/publication/query; обратная совместимость. |
| R-008 | P1 | Lab stabilization | 240 diagnostics (~3.46 MB) — закономерный исследовательский актив, не повод прекращать тестирование. После исследований выделить reusable datasets/selection/reconstruction/evaluators/evidence/reporting/registry; сохранить старые эксперименты и воспроизводимость. |
| R-009 | P1 | Lab NOW / stabilization | HostEngine phases injection, clone, seed — сохранить. Реестр phases/order support, ruleset capabilities, evidence levels, supported/unsupported conditions. Empty phase pipeline допускает увеличение turn: явно отделить sandbox от полноценного Host. Не путать isolated tests с полной интеграцией. |
| R-010 | P1 | Intel maintenance / Frontend | Browser regressions: переключение игры/observer/turn, surveyed planets, own Virgo/Gemini/enemy Gorbie, Intel vs Combat, viewport/layers, screenshots. Public/synthetic fixtures, no private artifacts. |
| R-011 | P1 | Frontend | PrivateIntelMap.tsx (1061 lines, ~20 state declarations, 8 effects), PixiMapCanvas.tsx (1177 lines, 11 effects), large services. Разделить data/state/renderer/interactions, использовать явные контракты. |
| R-012 | P1 | Frontend | PixiMapCanvas.tsx:733 removeChildren/destroy then rebuild: измерить FPS и CPU, persistent layer containers, incremental update. Реальная просадка FPS не измерена. |
| R-013 | P1 | Integration | Cross-repo contract tests: combat terminal damage/crew/ammo/capture/sequence; movement positions/fuel/phase ordering/rounding/abstention. |
| R-014 | P2 | Lab stabilization | Систематизировать handoff и исторические docs, не удалять доказательства и источники. |
| R-015 | P2 | Lab stabilization / Frontend | SQL/CPU/RAM profiling, benchmark baseline, measure before optimize. |
| R-016 | P1 | Intel maintenance / Frontend | planetSurveyMarker.ts uses positive fields while observationView.ts treats zero as known; backend normalization/disclosure semantics, no blanket unknown=zero or zero=unknown. |
| R-017 | P1 | Lab stabilization / Intel maintenance | Incremental quality gates: Ruff, mypy/Pyright, ESLint, Hypothesis, coverage, import-linter, browser tests. Baseline existing violations, no giant formatting PR. |

## Guardrails

- Исследовательские скрипты, тесты и разнообразие механик являются приоритетным активом Lab, не метрикой незавершенности или дефектом сами по себе. Не переписывать их ради размера файлов.
- Сохранить distinction DOCUMENTED / TESTED / CORPUS_OBSERVED / DIFF_VERIFIED / INFERRED; независимые accepted Host orders/phase receipts нужны для причинных утверждений. Не обещать точную идентичность оригиналу до проверки соответствующей области.
- Сохранить immutable corpus generations, CURRENT, sealed heldout32 и действующие frozen baseline boundaries. Не перестраивать базы ради рефакторинга.
- Не ослаблять observer isolation, не включать expanded sharing, не публиковать private payloads, секреты и личные сообщения.
- Каждый PR: существующий handoff/changelog/topic docs gate; проверять точный HEAD CI, не объявлять неподтвержденный prod или Host успех.
- Порядок работ утвержден владельцем; детализация реестра, стадии и критерии приемки — инженерная интерпретация, уточняемая по мере исследования.

## Связанные репозитории

- https://github.com/Numillyash/planets-lab
- https://github.com/Numillyash/planets-intel
