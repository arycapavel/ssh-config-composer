# ssh-config-composer

Composes one ssh client config from ordered TOML fragments. Each
`[[fragment]]` entry in `config/compose.toml` names a plain ssh snippet;
fragments are concatenated in manifest order and the first block to declare a
`Host` pattern owns it, matching ssh's own first-match rule.

```
bin/ssh-config-build --config config/compose.toml --output build/ssh_config
```

`bin/ssh-config-build --list` prints the resolved order, and `--check` parses
everything without writing. Tests: `tests/run-tests.sh`.
