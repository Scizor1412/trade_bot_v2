# Trade Bot v2 — Agent Instructions

### Repository Purpose
A production-grade autonomous trading system powered by a 4-role AI trading team (Context Analyst, Setup Analyst, Execution Expert, Risk Manager) integrated with MetaTrader 5 via the mt5linux bridge. The PM Agent acts as a Trading Strategy Expert and ruthless mentor, helping the user select and refine a multi-strategy approach (Elliott Wave, SMC/ICT, confluence-based, trend-following) before activating live trading. Trade decisions and results are stored in Postgres for self-learning and performance review.

### Technology Stack
- Language: Python 3.12
- Framework: FastAPI
- Database: Postgres 15 + pgvector (memory + trade decisions + trade results)
- Cache: Redis
- Message queue (if any): None
- Deployment target: Local machine (development) / Docker Compose (production)
- MT5 bridge: mt5linux (Wine-hosted MT5 terminal, bridge at localhost:18812)
- LLM invocation: `claude` CLI subprocess — NO direct Anthropic SDK imports in application code

### How to Run
```
docker-compose up -d          # start Postgres, Redis, mt5linux bridge
make install                  # install Python dependencies
make test                     # run full test suite
make test-unit                # run unit tests only
make lint                     # ruff + mypy
make run                      # start live trading loop (requires MT5 terminal)
make backtest SYMBOL=GOLD START=2025-01-01 END=2025-12-31   # run backtest
make migrate                  # run pending DB migrations
```

### Project Structure Notes
- `src/infrastructure/` — MT5 client, data stream, news filter, DB manager (ported from tradebot v1)
- `src/data_pipeline/` — Elliott Wave analyzer, indicator calculations, repository pattern for DB access
- `src/trading_team/` — Context Analyst, Setup Analyst, Execution Expert, Risk Manager, shared Pydantic models
- `src/backtester.py` — walk-forward backtester (replays full trading team pipeline on historical data)
- `src/main.py` — main trading loop; run modes: `--mode live | paper | backtest`
- `db/migrations/` — numbered SQL migration files; never edit a committed migration
- `agents/` — system instructions for all agents; owned by Architect
- `.team/` — team configuration and governance; owned by Architect

### Key Conventions
- All Python code in `snake_case`; classes in `PascalCase`
- Absolute imports only: `from src.module import function`
- All database access via repository pattern in `src/data_pipeline/`
- All inter-agent data transfer via Pydantic models in `src/trading_team/models.py`
- LLM agents (Context Analyst, Setup Analyst) invoked via `claude` CLI subprocess — never import `anthropic` directly
- New features must include unit tests in `tests/` subdirectory relative to the module
- All MT5 calls go through `MT5Client` singleton — no raw `mt5.*` calls outside `src/infrastructure/mt5_client.py`

### What NOT to Change
- `agents/` — system instructions; owned by Architect; require ADR for changes
- `db/migrations/` — committed migrations are immutable; add new migration file for any schema change
- `.team/` — governance config; require Architect approval

### Testing Notes
- Unit tests use pytest; run with `make test-unit`
- Integration tests require a running Docker Compose stack: `make test`
- Backtester tests use fixtures in `tests/fixtures/` (historical OHLC CSV files)
- Never use a live MT5 connection in tests — mock via `tests/mocks/mt5_mock.py`

### Domain Glossary
| Term | Definition |
|---|---|
| Context Analyst | AI agent (LLM via claude CLI) that assesses market regime, trend bias, and key levels each trading cycle |
| Setup Analyst | AI agent (LLM via claude CLI) that identifies valid trade setups matching the approved strategy |
| Execution Expert | Python code agent that places and manages orders via MT5Client |
| Risk Manager | Python code agent that enforces drawdown limits, lot sizing, spread gates, and position caps |
| PM Agent | Trading Strategy Expert and ruthless mentor; consults user to select, refine, and stress-test strategies |
| Context Report | Pydantic model output from Context Analyst: regime, bias, key_levels, stress_score |
| Setup Signal | Pydantic model output from Setup Analyst: valid, entry, sl, tp, rr_ratio, confidence, reasons |
| Risk Decision | Pydantic model output from Risk Manager: approved, lot_size, reason |
| Strategy Spec | Approved strategy document produced by PM Agent after mentor interview; stress-tested by Context Analyst before activation |
| Impulse | A 5-wave motive Elliott Wave pattern in the direction of the trend |
| Correction | A 3-wave (A-B-C) Elliott Wave pattern against the trend |
| Invalidation | A price level that voids the current wave count or setup |
| SMC | Smart Money Concepts — trading framework focusing on order blocks, FVGs, and institutional levels |
| ICT | Inner Circle Trader methodology — market structure, liquidity, and time-based entry models |
| FVG | Fair Value Gap — an imbalance in price leaving an unfilled area on the chart |
| Order Block | Last opposing candle before a strong impulse move; institutional accumulation/distribution zone |
| MT5 Terminal | Desktop MetaTrader 5 application required for broker connectivity (runs in Wine via mt5linux) |
| mt5linux bridge | Python bridge allowing Linux processes to communicate with a Wine-hosted MT5 terminal |

---

## Operating Model Reference

This repository follows the Development Team Operating System.

Key documents:
- Workflow: `docs/WORKFLOW.md`
- Task contracts: `contracts/ISSUE_CONTRACT.md`
- Agent skills: `docs/skills/AGENT_SKILLS.md`
- Quality gates: `docs/QUALITY_GATES.md`
- Guardrails: `docs/GUARDRAILS.md`
