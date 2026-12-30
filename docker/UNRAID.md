# The Bay 13 server on Unraid

For 64-bit Intel or AMD. It needs no graphics card and keeps no files. You only do this once.

1. **Stop the old server**, if there is one: they can't both have the port.

2. **Get the template.** Open Unraid's terminal (the `>_` at the top right) and paste this:

   ```sh
   curl -fsSL -o /boot/config/plugins/dockerMan/templates-user/my-Bay13-Server.xml https://raw.githubusercontent.com/AlexLovelock22/bay-13/main/docker/bay13-server.xml
   ```

3. **Add it.** Docker tab, **Add Container**, and pick **Bay13-Server** in the Template list. Change the bots
   and match length if you like, then **Apply**.

4. **The router.** Port **8442** has to be sent on to the Unraid box, as **UDP**. A TCP rule isn't enough. If the old server used it from
   the same machine, that's done already.

5. **Check it.** Click its icon, then **Logs**. It should say `Bay 13 server: listening on UDP port 8442`, and then who joins and leaves.

6. **Turn on updates.** Install **CA Auto Update Applications** from the Apps tab. In its settings, turn on Docker updates for
   `Bay13-Server`, daily, at an hour nobody plays: updating restarts it, which ends the match. To update by hand instead, use
   **check for updates** on the Docker tab.

## If something goes wrong

- **It can't download the image, or says "denied":** it may still be private on GitHub. Tell Alex.
- **Players are told they have a different version:** they need the newest game, or the server hasn't updated yet.
- **An update broke it:** change `latest` in Repository to an older one, such as `v8`. They're listed on
  [its page](https://github.com/AlexLovelock22/bay-13/pkgs/container/bay13-server).

## Without Unraid

```sh
docker run -d --name bay13-server --restart unless-stopped -p 8442:8442/udp ghcr.io/alexlovelock22/bay13-server
```

# The database

For players' accounts, which the accounts service below looks after. **Nobody can sign in until the released game knows the address, so set these up and try them first.** It's the
official PostgreSQL, so there's nothing of ours in it to build. It can't be reached from the internet or the home network, only by containers on a Docker network of its own.
**Don't open a port for it.**

1. **Keep Docker networks, when it suits you.** In Settings, Docker, with Advanced View on, **Preserve user defined networks** should be **Yes**. Docker has to be
   stopped to change it, so if it says No, carry on and leave it till you've stopped Docker anyway. Till then, the network made below may be gone after Docker restarts: make it
   again, and start the containers that use it.

2. **Make the network and get the template.** In Unraid's terminal:

   ```sh
   docker network create bay13
   curl -fsSL -o /boot/config/plugins/dockerMan/templates-user/my-Bay13-Database.xml https://raw.githubusercontent.com/AlexLovelock22/bay-13/main/docker/bay13-database.xml
   ```

3. **Make up a password.** This prints a good one. Keep it in a password manager: the accounts service will need it too. Don't put it in chat or on GitHub.

   ```sh
   openssl rand -hex 24
   ```

4. **Add it.** Docker tab, **Add Container**, and pick **Bay13-Database** in the Template list. Paste in the password, then **Apply**.

5. **Check it.** This should say `accepting connections`:

   ```sh
   docker exec Bay13-Database pg_isready -U bay13 -d bay13
   ```

Leave the repository at `postgres:18`. Small updates to 18 are fine, but 19 can't read 18's files without moving them across first.

## Backing it up

Copying its folder while it runs can make a broken copy, so have it write its own. Install **User Scripts** from the Apps tab, add
this as a new script, and set it to run daily. It keeps two weeks of them.

```sh
#!/bin/bash
set -e
to=/mnt/user/appdata/bay13-backups
umask 077
mkdir -p "$to"
file="$to/bay13-$(date +%F).dump"
docker exec Bay13-Database pg_dump -U bay13 -Fc bay13 > "$file.part"
mv "$file.part" "$file"
find "$to" -name 'bay13-*.dump' -mtime +14 -delete
```

Run it once by hand, and see that there's a file. They're on the same machine as the database, so once there are real players in it, copy them somewhere else too.

To put one back, which **replaces what's in the database now**:

```sh
docker exec -i Bay13-Database pg_restore -U bay13 -d bay13 --clean --if-exists --single-transaction < /mnt/user/appdata/bay13-backups/bay13-2027-01-31.dump
```

# The accounts service

It needs the database first. It keeps no files of its own.

1. **An https address for it**, such as `accounts.` in front of a name you have. Point it at port **8480** on the Unraid box in your reverse proxy
   (Nginx Proxy Manager, SWAG and so on), with a certificate. Only the proxy should reach 8480: don't open it on the router.

2. **Get the template.**

   ```sh
   curl -fsSL -o /boot/config/plugins/dockerMan/templates-user/my-Bay13-Accounts.xml https://raw.githubusercontent.com/AlexLovelock22/bay-13/main/docker/bay13-accounts.xml
   ```

3. **Make up a key** for the match server, with `openssl rand -hex 32`. Keep it as safe as the password: whoever has it can give anyone anything.

4. **Add it.** Docker tab, **Add Container**, and pick **Bay13-Accounts**. Put in the address, the database's password and the key, then **Apply**.

5. **Check it.** Its log should say `Bay 13 accounts: ready at https://...`, and opening that address with `/health` after it should say `{"ok":true}`.

6. **Turn on updates** for it, at the same time of day as `Bay13-Server`. It brings the database up to date by itself when it starts.

7. **Tell the match server.** Edit `Bay13-Server`, and put the same https address in **Accounts** and the same key in **Accounts key**. A container made before it had those needs
   them adding as variables: `BAY13_ACCOUNTS` and `BAY13_MATCH_KEY`. Its log should then say `Everyone has to be signed in`. **Only do this once the game people have can
   sign in**, or nobody can play.

To see who's been playing, give `Bay13-Accounts` a **Matches page password** (`BAY13_PAGE_KEY`, at least 16 letters), and open its address with `/battles` after it. Any user name will do.

So players see which of their Steam friends play, give `Bay13-Accounts` a **Steam key** (`BAY13_STEAM_KEY`). Steam gives one out at https://steamcommunity.com/dev/apikey, to accounts that have spent
at least $5 there: any domain name will do. It's a secret, so it only ever goes in that setting. Without one, or if it stops working, friend codes still do. A container made before this needs it
adding as a variable.

The staff page is at `Bay13-Accounts`' address with `/staff` after it. Its owner is in the code (`OURS` in `accounts/Settings.cs`), unless **Owner** (`BAY13_OWNER`) has another Steam ID in it. They sign in with
Steam to see reports, kick and ban players, and say who else is staff.

`Bay13-Server` ends every match and pays for it when it's stopped, which takes a few seconds, so don't have anything kill it sooner than Docker's usual 10. If its updates are at a set time, put that in **Restart
time** (`BAY13_RESTART`, such as `04:00`, in UTC), and players are warned from 15 minutes before.

The website reads everyone's matches from `/public` on the same address. That needs no password, as it only has what's on the site: names, results and robots.

If the accounts service stops, nobody new can join, but matches carry on. What they earn is kept until it's back, unless `Bay13-Server` is updated before then.
