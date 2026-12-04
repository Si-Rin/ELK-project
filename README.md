[English](README.md) | [Français](README.fr.md)

# Attack / Defense Lab --- Cybersecurity Practical Assignment

> ⚠️ **Educational project developed as part of a cybersecurity
> practical assignment --- isolated environment, for learning purposes
> only.**
>
> The tools and intentionally vulnerable targets in this repository must
> only be launched within the laboratory's Docker network. Never direct
> these tools at any system you do not own or for which you do not have
> written authorization.

## 1. Objective

This project uses Docker to simulate a small segmented corporate network
in order to study the complete **attack → detection → response → log
analysis** lifecycle:

1.  An **attacker** container (Kali Linux) performs reconnaissance and sends HTTP requests to the targets.
2.  A **firewall** (Ubuntu + iptables) acts as the only gateway between the attacker and the target zone.
3.  It monitors the web server's access logs and **automatically blocks** any IP address generating excessive traffic.
4.  The **ELK** stack (Elasticsearch, Logstash, Kibana) centralizes nginx and firewall logs for analysis.

## 2. Architecture

``` text
            attacker_net 172.21.0.0/24                 dmz 172.20.0.0/24
 ┌──────────────────┐       ┌─────────────────────┐       ┌────────────────────────┐
 │ attacker_node    │       │ firewall_node       │       │ web_server (nginx)     │
 │ Kali  .21.10     ├──────►│ .21.2  ◄─► .20.2    ├──────►│ .20.10                 │
 └──────────────────┘       │ iptables + rsyslog  │       │ metasploitable .20.11  │
                            │ watch_and_block.sh  │       │ elasticsearch  .20.20  │
                            └─────────┬───────────┘       │ logstash       .20.21  │
                                      │ reads access.log  │ kibana         .20.22  │
                                      ▼                   └────────────────────────┘
                              ./nginx/logs  ──────────────►  Logstash ► Elasticsearch ► Kibana
                              ./firewall/logs ────────────►
```

  -----------------------------------------------------------------------------------
  Service            Image / Build                Role              Network(s)
  ------------------ ---------------------------- ----------------- -----------------
  `attacker`         `kalilinux/kali-rolling`     Attacker's        `attacker_net`
                     (hping3, nmap, metasploit,   workstation; can  
                     curl, netcat...)             only access the   
                                                  firewall          

  `firewall`         `ubuntu` + iptables,         Filtering         `attacker_net`
                     rsyslog, gawk                router +          and `dmz`
                                                  automatic         
                                                  blocking          

  `nginx`            `nginx` + iproute2           Web target, JSON  `dmz`
                                                  logs              

  `metasploitable`   `tleemcjr/metasploitable2`   Intentionally     `dmz`
                                                  vulnerable target 
                                                  (vsftpd, etc.)    

  `elasticsearch`,   Elastic Stack 8.15.0         Log collection    `dmz`
  `logstash`,                                     and visualization 
  `kibana`                                                          
  -----------------------------------------------------------------------------------

## 3. How It Works

### 3.1 Network Isolation Through Routing

At startup, `attacker/entrypoint.sh` adds a route to `172.20.0.0/24`
**through the firewall** (`172.21.0.2`). `nginx/entrypoint.sh` does the
reverse to route traffic back to `172.21.0.0/24` through `172.20.0.2`.
The firewall enables `net.ipv4.ip_forward`. Therefore, the attacker has
no network interface in the DMZ: all traffic must pass through the
firewall.

### 3.2 iptables Rules (`firewall/entrypoint.sh`)

-   `FORWARD DROP` policy (all traffic is denied by default).
-   Allows return traffic (`ESTABLISHED,RELATED`).
-   Allows traffic from `attacker_net` to `web_server` on **port 80
    only**.
-   Allows traffic from `attacker_net` to `metasploitable` on all ports
    (for scanning purposes).
-   All other traffic is logged with the `FW-DROP:` prefix and then
    rejected.

### 3.3 Automatic Blocking (`firewall/watch_and_block.sh`)

The script continuously reads nginx's `access.log` file (mounted as
read-only):

1.  Extracts `remote_addr` from each JSON line.

2.  Records `timestamp + IP` and counts the requests originating from
    that IP within a sliding time window.

3.  Once the threshold of **10 requests within 10 seconds** is reached,
    it inserts the iptables rule `iptables -I FORWARD -s <IP> -j DROP`
    and writes a log entry to `firewall/logs/firewall.log`:

    `BLOCKED-IP: SRC=… ACTION=DROP REASON=rate-limit-exceeded COUNT=…`

The threshold and time window are defined as variables at the beginning
of the script (`THRESHOLD`, `WINDOW`). This is the educational
implementation of the threshold-based rule.

### 3.4 Log Collection and Analysis (`logstash.conf`)

-   **nginx**: Reads `access.log` (JSON codec, `json_combined` format
    defined in `nginx/conf/default.conf`), converts `time_local` into
    `@timestamp`, and assigns data types to `status`, `body_bytes_sent`,
    and `request_time`. Index: `nginx-logs-YYYY.MM.DD`.
-   **Firewall**: Reads `/var/log/firewall/*.log`, uses Grok to extract
    `src_ip`, `action`, `reason`, and `count`. Index:
    `firewall-logs-YYYY.MM.DD`.
-   Kibana (http://localhost:5601) allows you to create data views for
    these two index patterns.

## 4. Usage

Prerequisites: Docker and Docker Compose, with approximately 2 GB of
available RAM.

``` bash
docker compose up -d --build        # starts the lab
docker compose ps                   # checks the services
docker exec -it attacker_node bash  # opens the attacker's workstation
```

A harmless example to observe the firewall's response, run from
`attacker_node`:

``` bash
curl -s http://172.20.0.10/                    # normal request → 200
curl -s http://172.20.0.10/page-inexistante    # → 404, visible in Kibana
for i in $(seq 1 12); do curl -s -o /dev/null http://172.20.0.10/; done
# ≥ 10 requests within 10 seconds: IP 172.21.0.10 is blocked; check firewall/logs/firewall.log
```

To reset the blocking rule: `docker compose restart firewall`.

To shut down the entire environment: `docker compose down` (add `-v` to
delete Elasticsearch data).

## 5. Directory Structure

``` text
.
├── docker-compose.yml        # main laboratory configuration
├── logstash.conf             # nginx + firewall pipeline
├── attacker/                 # Kali image + entrypoint (routes through the firewall)
│   └── data/                 # example results (nmap, curl, msfdb…)
├── nginx/                    # image, JSON log configuration, generated logs
└── firewall/                 # iptables, watch_and_block.sh, rsyslog, logs
```

## 6. Repository Security Audit

  -----------------------------------------------------------------------
  Check                               Result
  ----------------------------------- -----------------------------------
  Passwords, tokens, API keys,        **None found** (searches for
  private keys in                     `password`, `secret`, `token`,
  `docker-compose.yml`, Dockerfiles,  `key`, `auth`,
  scripts, `logstash.conf`            `BEGIN … PRIVATE KEY`, and
                                      AKIA/ghp\_/xox... formats). No
                                      placeholders were therefore
                                      necessary.

  `.env` files or hidden files        None

  Email addresses                     None

  IP addresses                        Private ranges only
                                      (172.16--21.x.x, 127.0.0.1)

  Logs and example results            Laboratory data only; contain
                                      container MAC addresses and the
                                      host's WSL2 kernel version (minor
                                      information).
  -----------------------------------------------------------------------

### Points to Note (Non-Blocking, No Changes to Existing Behavior)

-   **Elastic security is disabled** (`xpack.security.enabled=false`),
    and Elasticsearch is exposed on `9200:9200`: acceptable in an
    isolated laboratory environment, but it must never be exposed
    publicly. To restrict access to the local machine, replace it with
    `"127.0.0.1:9200:9200"`.
-   If authentication is enabled in the future, **do not** put the
    password directly in the Compose file. Use an untracked `.env` file,
    for example, `ELASTIC_PASSWORD=<TO_BE_DEFINED>`, referenced through
    `${ELASTIC_PASSWORD}`, and add `.env` to `.gitignore`.
-   `:latest` images (nginx, Ubuntu) and elevated capabilities
    (`NET_ADMIN`, `NET_RAW`, `SYS_ADMIN`): convenient for a practical
    assignment, but image versions should be pinned and capabilities
    restricted outside the laboratory environment.

## 7. Known Limitations

-   Blocking relies on a simple threshold: a legitimate shared IP address (NAT) could be blocked incorrectly (false positive).
-   The `/tmp/blocked_ips.txt` list is not persistent.

## 8. Intended Use

This repository is intended for educational purposes and defensive log analysis.
