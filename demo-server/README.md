# demo-server

A small, self-contained stand-in for the two services the Volgatech app talks
to, so RuStore moderators can sign in with a test account and see a believable,
made-up dataset. It needs only Python 3.11+ and the standard library.

One process serves both:

- the **cabinet API** (REST, under `/api/`) — auth, profile, calendar, exams
  and the person photo;
- the **mailbox** (`/EWS/Exchange.asmx`) — an Exchange Web Services endpoint
  with an NTLM handshake, seeded folders and a few Russian letters.

Nothing is real. Every name, letter and schedule is made up, no credentials are
stored in the repository, and all state lives in memory, seeded fresh on start.

## Test account

- **App login:** `demo`, any password.
- **Mail login:** `demo` (also `MARSTU\demo` or `demo@marstu.net`), any
  password.

The person behind the account is «Иванов Иван Иванович», with one main
appointment and one hourly («Почасовик») appointment.

## Run it

With Python 3.11 or newer:

```sh
cd demo-server
python server.py
```

Or with Docker:

```sh
docker build -t demo-server demo-server
docker run -p 8080:8080 demo-server
```

The server listens on `:8080` (override with the `PORT` environment variable).

## Point the app at it

The app's endpoints are fixed (`https://api.volgatech.net` for the cabinet API,
`https://mail.volgatech.net/EWS/Exchange.asmx` for mail), so run the demo
server behind a reverse proxy that terminates TLS for those two hostnames and
map the names to the proxy host in `/etc/hosts` (or your DNS). The server
itself speaks plain HTTP.

**Caddy** (`Caddyfile`):

```
api.volgatech.net, mail.volgatech.net {
    tls internal
    reverse_proxy localhost:8080
}
```

**nginx**:

```nginx
server {
    listen 443 ssl;
    server_name api.volgatech.net mail.volgatech.net;

    ssl_certificate     /path/to/fullchain.pem;
    ssl_certificate_key /path/to/privkey.pem;

    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
    }
}
```

The EWS NTLM handshake authenticates the TCP connection, so the proxy must
keep the same upstream connection for a whole session (both examples above do).

## Tests

```sh
cd demo-server
pip install -r requirements.txt
pytest
```

The tests replay the exact SOAP requests the app's own tests use and check the
key fields of the responses: the cabinet endpoints, the NTLM handshake, and the
EWS operations FindFolder, GetFolder, FindItem, GetItem, UpdateItem, MoveItem,
DeleteItem, CreateItem (including the deferred-send 0x3FEF property that files
a letter into the Outbox), ResolveNames, GetUserConfiguration and the
out-of-office settings.
