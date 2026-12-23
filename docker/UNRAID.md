# The Bay 13 server on Unraid

For 64-bit Intel or AMD. It needs no graphics card and keeps no files. You only do this once.

1. **Stop the old server**, if there is one: they can't both have the port.

2. **Get the template.** Open Unraid's terminal (the `>_` at the top right) and paste this:

   ```sh
   curl -fsSL -o /boot/config/plugins/dockerMan/templates-user/my-Bay13-Server.xml https://raw.githubusercontent.com/AlexLovelock22/bay-13/main/docker/bay13-server.xml
   ```

3. **Add it.** Docker tab, **Add Container**, and pick **Bay13-Server** in the Template list. Put in the **Password**: Alex has it, and
   it's the one in the players' `server.cfg`. Leave the rest, or change the bots and match length. **Apply**.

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
docker run -d --name bay13-server --restart unless-stopped -p 8442:8442/udp -e BAY13_PASSWORD=... ghcr.io/alexlovelock22/bay13-server
```
