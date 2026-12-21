from dataclasses import dataclass
from typing import Tuple


class MigrationError(Exception):
    pass


@dataclass(frozen=True)
class Migration:
    id: str
    sql: str
    requires: Tuple[str, ...] = ()


def apply(conn, migrations, target=None, dry_run=False):
    raise NotImplementedError
