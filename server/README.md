# The drop box for reports

Someone clicks **Tell us how it's going**, reads what will be sent, and clicks **Send it**. Their Mac locks the report with the maker's public key (`Sources/FreebirdCore/Courier.swift`) and posts it here.

- `dropbox.py` takes locked files and nothing else. It can't read them, list them or hand them back. It keeps no addresses, takes 12 a day from one place, and deletes them after 60 days.
- `freebird-reports.service` runs it as a throwaway user that can only write to its own folder.
- `tunnel.yml` and `freebird-tunnel.service` connect one web address to it through Cloudflare, so no port is opened.
- `scripts/reports.sh` is for the maker. It fetches reports, opens them with the key in the keychain, and clears them from the server.

If you run your own copy of Freebird, make your own key with `bird report-key` and change `key` and `place` in `Courier.swift`.
