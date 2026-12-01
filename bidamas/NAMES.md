# The bidama name ledger

Every bidama and level in this repository has a row here, carried from pleme-io/blue's `bidamas/NAMES.md` when the bidama moved.

## The ledger

| name | kanji | gloss | swept | verdict | note |
|---|---|---|---|---|---|
| `banchi` | 番地 | lot number (an address) — IPv4 addresses and prefixes as values: a dotted quad or a CIDR read, one prefix held by another, subnets carved and hosts numbered as Terraform's `cidrsubnet` and `cidrhost` give them, and prefixes that overlap refused, each refusal scoped to its entry | 2026-12-01 | KEEP_WITH_NOTE | Swept 2026-12-01 twice with `rg --no-ignore -i -w` over ~/code/github/pleme-io: the only hit is the infrastructure plan that named it (control `happa`: 71 files); no repo directory, no `bidama-*` repo, no ledger row. Note: "address" in `happa` means a Terraform resource address, so the gloss is written "IP address". Born as its own repository; `toride`'s address words (`parse_cidr`, `ip_int`, `int_ip`, `span`, `inside?`) and `ukai`'s (`ipv4?`, `every_octet`, `octet?`) move onto it when those bidamas leave blue. |
