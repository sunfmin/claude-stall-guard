#!/bin/bash
# A prompt that holds an open but idle loopback connection (a keepalive)
# while it blocks: no bytes move, so it must still be judged a stall.
python3 - <<'PY'
import socket, time

srv = socket.socket()
srv.bind(('127.0.0.1', 0))
srv.listen(1)
c = socket.create_connection(srv.getsockname())
conn, _ = srv.accept()
print('Ok to proceed? (y/N)', flush=True)
time.sleep(300)
PY
