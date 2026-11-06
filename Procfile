judge: bin/mise-local exec -- sh -c 'cd python && exec uv run --extra judge uvicorn fluency.services.judge:app --host 127.0.0.1 --port 5001'
speech: bin/mise-local exec -- sh -c 'cd python && exec env SPEECH_ENGINE=scripted uv run --extra speech uvicorn fluency.services.speech:app --host 127.0.0.1 --port 5002'
s3: bin/mise-local exec -- versitygw --port 127.0.0.1:5003 --health /health --quiet posix --fsync --nometa storage/s3
app: bin/mise-local exec -- sh -c 'cd elixir && exec mix phx.server'
