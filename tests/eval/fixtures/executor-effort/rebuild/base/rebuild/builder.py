from dataclasses import dataclass
from typing import Callable


class CycleError(Exception):
    pass


@dataclass
class Rule:
    version: str
    run: Callable


class Builder:
    def __init__(self, rules, read, state):
        self.rules, self.read, self.state = rules, read, state
        self.errors = {}

    def build(self, targets):
        raise NotImplementedError

    def output(self, name):
        raise NotImplementedError
