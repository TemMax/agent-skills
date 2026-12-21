from dataclasses import dataclass
from typing import Any, Optional


@dataclass
class Result:
    status: str
    value: Any = None
    error: Optional[BaseException] = None
    attempts: int = 0
