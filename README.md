# ElixirAi Math Stream

![Demo](demo.gif)


Phoenix app for a simple math streaming workflow:

- Phoenix LiveView UI for streamed pipeline events
- Native Elixir arithmetic fallback for direct numeric expressions
- Local SymPy backbone for symbolic math
- Optional NVIDIA NIM fallback for natural-language parsing
- Optional Wolfram short-answer fallback

## Screenshots

### Landing page

![Landing page](docs/screenshots/home.png)

### NIM-backed derivative flow

![NIM-backed derivative flow](docs/screenshots/nim-derivative.png)

## Boot

1. Run `mix setup`
2. Run `mix math.setup`
3. Copy `.env.example` values into your shell or env manager if you want NVIDIA NIM or Wolfram enabled
4. Start the app with `mix phx.server`

Open `http://localhost:4000`.

## Environment

- `NVIDIA_NIM_API_KEY`: enables the NIM parse fallback
- `NVIDIA_NIM_MODEL`: defaults to `mistralai/mathstral-7b-v0.1`
- `NVIDIA_NIM_BASE_URL`: defaults to `https://integrate.api.nvidia.com/v1`
- `WOLFRAM_APP_ID`: enables Wolfram fallback answers
- `WOLFRAM_BASE_URL`: defaults to `https://api.wolframalpha.com`
- `ELIXIR_AI_PYTHON`: optional override for the Python executable; `.venv/bin/python` is autodetected

## Supported Queries

- `2 plus 2 * 5`
- `differentiate x^3 + 2x`
- `integrate sin(x)`
- `solve x^2 - 5x + 6 = 0 for x`
- `factor x^4 - 1`

## JSON API

Send `POST /api/math` with:

```json
{"query":"differentiate x^3 + 2x"}
```

Successful responses include:

- `provider`
- `answer`
- `latex`
- `problem`
- `steps`

## Test

Run `mix test`.

## Verified Run

- `mix test`: 10 passing
- `npx --yes cypress run --config-file tmp/cypress.config.js --browser chrome`: 2 passing
- Chrome DevTools manual run verified the natural-language flow:
  `Find the derivative of x cubed plus 2x`
  -> NVIDIA NIM structured parse
  -> SymPy evaluation
  -> `3*x**2 + 2`

Notes from the validated run:

- NVIDIA NIM works with `mistralai/mathstral-7b-v0.1` on the current API surface
- `WOLFRAM_APP_ID` is optional and was not enabled in the verified local run
