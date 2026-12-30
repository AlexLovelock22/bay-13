# Bay 13: adding the database and the accounts API

Two new containers for Unraid, next to `Bay13-Server`. It can all be done in one go.
**None of your other containers need stopping.**

| Container | What it's for | Port |
|---|---|---|
| `Bay13-Database` | PostgreSQL. Holds players' progress, robots and matches | None. Only the accounts API can reach it |
| `Bay13-Accounts` | The API the game, match server and website use. Builds from GitHub, like the match server | 8480, for your reverse proxy only |

## What you make up

| What | How | Who gets it |
|---|---|---|
| **Database password** | `openssl rand -hex 24` | Nobody. Keep it in a password manager |
| **Match key** | `openssl rand -hex 32` | Nobody. Keep it in a password manager |
| **Matches page password** (optional) | At least 16 letters | **Tell Alex** privately, if you set one. It opens a page of everyone's matches |

The web address is **`bay13-accounts.sconch.cc`**. It's built into the game, so it has to be exactly that. If you'd rather have another, tell Alex before you start.

## 1. The network

In Unraid's terminal, this makes a private network and fetches both templates. It doesn't touch anything that's running:

```sh
docker network create bay13
cd /boot/config/plugins/dockerMan/templates-user
curl -fsSL -o my-Bay13-Database.xml https://raw.githubusercontent.com/AlexLovelock22/bay-13/main/docker/bay13-database.xml
curl -fsSL -o my-Bay13-Accounts.xml https://raw.githubusercontent.com/AlexLovelock22/bay-13/main/docker/bay13-accounts.xml
```

**One setting to look at, with no rush:** in Settings, Docker, with Advanced View on, see if **Preserve user defined networks** says **Yes**. If it does, there's nothing to do.
If it says No, leave it for now, as changing it means stopping Docker. Change it next time you've stopped Docker anyway. Till then, Unraid may forget this network when Docker or the
server restarts, and these two won't start. If that happens, run `docker network create bay13` again and start them.

## 2. The database

1. Docker tab, **Add Container**, and pick **Bay13-Database** in the Template list.
2. Fill in **Password** with the database password. Leave everything else.
3. **Apply**.
4. Check it. This should say `accepting connections`:

   ```sh
   docker exec Bay13-Database pg_isready -U bay13 -d bay13
   ```

It starts empty, and the accounts API makes the tables. Leave it on `postgres:18`: version 19 can't read 18's files.

## 3. The web address

Point `bay13-accounts.sconch.cc` at port **8480** on the Unraid box in your reverse proxy, with an https certificate. **Don't open 8480 on the router.**

If it goes through Cloudflare, don't put any browser check or challenge on it: the game isn't a browser, so it couldn't get past one.

## 4. The accounts API

1. **Add Container**, and pick **Bay13-Accounts**.
2. Fill in:

   | Setting | What to put |
   |---|---|
   | **Address** | `https://bay13-accounts.sconch.cc`, with nothing after it |
   | **Database password** | The same one as before |
   | **Match server's key** | The match key |
   | **Matches page password** | Optional |
   | **Steam key** | Optional: `UNRAID.md` says how to get one |
   | **Owner** | Leave it empty |

3. **Apply**.
4. Check it. Open https://bay13-accounts.sconch.cc/health. It should say `{"ok":true}`.

If it doesn't, look at its log. `waiting for the database` means it can't reach `Bay13-Database`: see that both are on the `bay13` network. If the log says `ready` but the page won't
open, it's the reverse proxy.

## 5. Connect the match server

Do this last, once `/health` works. It makes the match server check who everyone is and save what they earn.

1. Update `Bay13-Server`, so it's on v15.1 or newer.
2. Edit it, and fill in these two:

   | Setting | What to put |
   |---|---|
   | **Accounts** | `https://bay13-accounts.sconch.cc` |
   | **Accounts key** | The match key |

   If it doesn't have them, it was made from an older template. Use **Add another Path, Port, Variable, Label or Device** at the bottom, choose **Variable**, and add one with the key
   `BAY13_ACCOUNTS` and another with the key `BAY13_MATCH_KEY`.
3. **Apply**. Its log should say `Everyone has to be signed in`.

From now on only people who've signed in can join. To undo it, empty both settings.

## 6. Updates

Turn on automatic updates for `Bay13-Accounts`, at the same time of day as `Bay13-Server`. Leave them off for the database.

## Then tell Alex

- [ ] It's done
- [ ] The matches page password, if you set one

**Don't send the database password or the match key.**
