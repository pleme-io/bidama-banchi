# bidama-banchi

banchi (番地): lot number (an address) — IPv4 addresses and prefixes as values: a dotted quad or a CIDR read, one prefix held by another, subnets carved and hosts numbered as Terraform's `cidrsubnet` and `cidrhost` give them, and prefixes that overlap refused, each refusal scoped to its entry

banchi (番地): a blue bidama: lot number (an address) — IPv4 addresses and prefixes as values

## Use

In a project's Bluefile:

```
source("bidama-banchi", "github:pleme-io/bidama-banchi", "bidamas")
```

Then run `blue lock .` and load it from a `.b` file:

```
use("banchi", ...)
```

## Develop

```
nix flake check
BLUE_PATH=bidamas blue test bidamas/banchi/banchi.b
```

`nix flake update blue` takes a new blue.

## History

Split from pleme-io/blue's `bidamas/banchi` with its history.
