#!/usr/bin/env python3
"""Give someone MyBinder Pro for free, change when it ends, or end it.

Usage, from the repository on the Mac (Python 3.9+, signed in with `aws login`):
  Backend/scripts/pro-access.py give ash forever "Friend of Chris"
  Backend/scripts/pro-access.py give ash@example.com 2027-12-23 "Sent great feedback"
  Backend/scripts/pro-access.py end ash "Asked to stop"
  Backend/scripts/pro-access.py show ash
  Backend/scripts/pro-access.py list

The person is a username or the email they sign in with, and must have signed
in to MyBinder once. Giving again replaces the earlier end date. The note (who
and why) is required and only the database admin can read it. Pro they bought
from Apple is separate: this never charges, changes or cancels it.

The command runs on the MyBinder server through AWS Systems Manager, because
only the server can reach the database. The server reads the database password
itself; this script never sees, prints or stores it. AWS keeps the command,
including the name and note, in the account's command history for 30 days.
"""
import argparse
import base64
import datetime
import json
import subprocess
import sys
import time

REGION = "us-east-1"
STACK = "MyBinder"

CHANGES = {
    "give": "select staff.grant_pro(:'who', nullif(:'ends_at', '')::timestamptz, :'note');",
    "end": "select staff.end_pro(:'who', :'note');",
}
STATUS = """select coalesce('@' || p.username, u.email, p.id::text) || ': ' || case
    when not p.is_pro then 'no free Pro'
    when p.pro_until is null then 'free Pro, no end date'
    when p.pro_until > now() then 'free Pro until ' || to_char(p.pro_until at time zone 'UTC', 'YYYY-MM-DD')
    else 'free Pro ended ' || to_char(p.pro_until at time zone 'UTC', 'YYYY-MM-DD') end
  from public.profiles p join auth.users u on u.id = p.id
"""
SHOW = STATUS + """where p.id = staff.pro_account(:'who');
select '  ' || to_char(created_at at time zone 'UTC', 'YYYY-MM-DD') || '  ' || action || '  ' || note
  from staff.pro_grants where user_id = staff.pro_account(:'who') order by id;"""
LIST = STATUS + "where p.is_pro order by 1;"

# Runs on the server as root. Same connection as Backend/aws/server/setup.sh.
REMOTE = """set -euo pipefail
secret=$(aws secretsmanager get-secret-value --region {region} --secret-id mybinder/db/admin --query SecretString --output text)
field() {{ jq -r ".$1" <<<"$secret"; }}
PGHOST=$(field host) PGPORT=$(field port) PGUSER=$(field username) PGPASSWORD=$(field password) PGDATABASE=$(field dbname)
export PGHOST PGPORT PGUSER PGPASSWORD PGDATABASE PGSSLMODE=verify-full PGSSLROOTCERT=/etc/mybinder/rds-ca.pem
text() {{ base64 -d <<<"$1"; }}
text {sql} | psql -X -q -At -v ON_ERROR_STOP=1 -v VERBOSITY=terse --single-transaction \\
  -v who="$(text {who})" -v ends_at="$(text {ends_at})" -v note="$(text {note})" -f -
"""


def remote_script(sql: str, who: str = "", ends_at: str = "", note: str = "") -> str:
    """Everything typed travels as base64, so quotes in a note can't run as shell or SQL."""
    encoded = {key: base64.b64encode(value.encode()).decode() or "''"
               for key, value in {"sql": sql, "who": who, "ends_at": ends_at, "note": note}.items()}
    return REMOTE.format(region=REGION, **encoded)


def end_time(text: str) -> str:
    """'forever', or a date. Noon UTC is that same date in nearly every time zone."""
    if text == "forever":
        return ""
    try:
        day = datetime.date.fromisoformat(text)
    except ValueError:
        raise argparse.ArgumentTypeError(f"'{text}' isn't 'forever' or a date like 2027-12-23")
    if day <= datetime.datetime.now(datetime.timezone.utc).date():
        raise argparse.ArgumentTypeError(f"{text} isn't in the future")
    return f"{day.isoformat()}T12:00:00Z"


def aws(*arguments: str) -> str:
    try:
        done = subprocess.run(["aws", *arguments, "--region", REGION, "--output", "json"],
                              capture_output=True, text=True)
    except FileNotFoundError:
        sys.exit("The AWS command line tool isn't installed.")
    if done.returncode != 0:
        sys.exit(f"{done.stderr.strip()}\nIf you're signed out of AWS, run `aws login` and try again.")
    return done.stdout


def run_on_server(script: str) -> str:
    outputs = json.loads(aws("cloudformation", "describe-stacks", "--stack-name", STACK))["Stacks"][0]["Outputs"]
    server = next(o["OutputValue"] for o in outputs if o["OutputKey"] == "ServerInstanceId")
    # AWS-RunShellScript uses sh; the script is bash.
    wrapped = f"echo {base64.b64encode(script.encode()).decode()} | base64 -d | bash"
    sent = json.loads(aws("ssm", "send-command", "--instance-ids", server, "--document-name", "AWS-RunShellScript",
                          "--parameters", json.dumps({"commands": [wrapped]})))
    command = sent["Command"]["CommandId"]
    for _ in range(30):
        time.sleep(2)
        found = json.loads(aws("ssm", "list-command-invocations", "--command-id", command, "--details"))["CommandInvocations"]
        if found and found[0]["Status"] not in ("Pending", "InProgress", "Delayed"):
            reply = json.loads(aws("ssm", "get-command-invocation", "--command-id", command, "--instance-id", server))
            if reply["Status"] != "Success":
                sys.exit(f"Nothing was changed. {reply['StandardErrorContent'].strip() or reply['Status']}")
            return reply["StandardOutputContent"].strip()
    sys.exit("The server hasn't answered yet, so the change may still go through. Check with `show` in a minute.")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    give = commands.add_parser("give", help="give free Pro, or change when it ends")
    give.add_argument("who", help="username or email")
    give.add_argument("ends_at", type=end_time, metavar="until", help="forever, or a date like 2027-12-23")
    give.add_argument("note", help="who they are and why, in quotes")
    end = commands.add_parser("end", help="end free Pro now")
    end.add_argument("who", help="username or email")
    end.add_argument("note", help="why, in quotes")
    commands.add_parser("show", help="one person's free Pro and its notes").add_argument("who", help="username or email")
    commands.add_parser("list", help="everyone with free Pro")
    options = parser.parse_args()

    if options.command == "list":
        print(run_on_server(remote_script(LIST)) or "Nobody has free Pro.")
        return
    if options.command == "show":
        print(run_on_server(remote_script(SHOW, options.who)))
        return
    if not options.note.strip():
        parser.error("the note can't be empty")
    sql = CHANGES[options.command] + "\n" + SHOW
    print(run_on_server(remote_script(sql, options.who, getattr(options, "ends_at", ""), options.note)))


if __name__ == "__main__":
    main()
