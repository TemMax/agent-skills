from dataclasses import dataclass


@dataclass(frozen=True)
class Rule:
    kind: str
    at: str
    tz: str
    weekdays: tuple = ()
    day: int = 1
