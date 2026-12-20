# Let's Encrypt issuance log

Decision: the wildcard certificate is REISSUED on every rebuild. It is not backed up.
The Secret wildcard-tls is deleted with the cluster. A backup would mean storing the
private key outside the cluster, so it is left as a follow-up.

Production limits: 5 identical certificates per 7 days, 5 failed validations per hour.
There is no way to ask what is left, so we count here and cross-check at crt.sh
(search linkly-platform.click).

Remaining in the window: 5 minus the production lines below from the last 7 days.
Rule: after 3 production issuances in 7 days, use staging until the week passes.

| Date | Cluster build | Issuer | Result |
|---|---|---|---|
| 19-12-2026 | Saturday build | staging | Ready, notAfter 21-02-2027 |