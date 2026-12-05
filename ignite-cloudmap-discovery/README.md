# ignite-cloudmap-discovery
Feasibility study: can Apache Ignite 2.18.0 server nodes on ECS Fargate form a cluster, and keep it after a task is replaced, with only `TcpDiscoveryVmIpFinder` pointed at an AWS Cloud Map DNS name, and can TAK-style client nodes find them the same way? The question, the pass/fail criteria and the result are in [REPORT.md](REPORT.md).
## Layout
| Path | Content |
|---|---|
| `docker/` | Image: stock Apache Ignite 2.18.0 (checksum verified) on Temurin 17. `server.xml` is the server configuration, `entrypoint.sh` starts it (and logs DNS changes), `Client.java` is an Ignite client configured like TAK Server's cluster mode. |
| `cdk/` | The throwaway stack `IgniteDiscoverySpike`: ECS cluster, private Cloud Map namespace `ignite-spike.local`, a Fargate service of 2 server tasks registered as an A record (TTL 10 s), a client task definition, a security group. |
| `scripts/` | `00-env.sh` (profile and CDK context), `lib.sh`, and the experiments `10-c1.sh`, `20-replace.sh`, `30-clients.sh`, `40-freeze.sh`. |
| `results/` | Raw output of each run that the report quotes. |
## Reproduce
Needs: AWS credentials for the Dev account (profile `syd`, ap-southeast-6) with CDK bootstrapped, Docker, Node.js, and a checkout with `node_modules` for `aws-cdk-lib` (the study linked the one of tak-infra into `cdk/`). ECS Exec is used for the hard-kill and freeze tests (session-manager-plugin installed).
1. `cd cdk && source ../scripts/00-env.sh && npx cdk deploy IgniteDiscoverySpike $CDK_CONTEXT` builds the image and deploys the stack (about 3 minutes). Context switches: `--context waitForOwnAddress=0` (run 1: Ignite starts at once), `--context openPortRanges=false` (security group allows only 47500 and 47100), `--context failureDetectionMs=<ms>`.
2. For a cold start, set the desired count to 0, wait until no task is left, then set it to 2: `aws ecs update-service --cluster ignite-spike --service ignite --desired-count 2`.
3. `scripts/10-c1.sh` shows both servers and their logs. `scripts/30-clients.sh` runs C4. `CLIENT_KEY=keyC scripts/20-replace.sh graceful` and `CLIENT_KEY=keyD scripts/20-replace.sh hard` run C2, C3 and C5. `scripts/40-freeze.sh` runs the frozen-server test (about 15 minutes at the 600 s timeout) and `scripts/41-freeze-join.sh` the same with a client whose JVM starts at the freeze; run them with `FD=<seconds>` set to the timeout under test (it only labels the output).
4. Tear down: `cd cdk && npx cdk destroy IgniteDiscoverySpike`.
The Ignite console log is in quiet mode, which still prints the `Topology snapshot` lines; the full log is `/opt/ignite/work/log/ignite-*.log` inside the task.
## Notes
Runs 1 and 2 happened on the first image and stack; `waitForOwnAddress` and `openPortRanges` were added to the stack afterwards so the report could separate the two causes. The scripts in `scripts/` are the ones used for runs C and D and the later tests; runs 1 and 2 were observed with `10-c1.sh` and ad hoc ECS Exec commands (their output is in `results/`).
