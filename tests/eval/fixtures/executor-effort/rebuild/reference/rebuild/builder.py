import base64
import hashlib
from dataclasses import dataclass
from typing import Callable


class CycleError(Exception):
    pass


class _InputFailed(Exception):
    pass


@dataclass
class Rule:
    version: str
    run: Callable


def _digest(content):
    return hashlib.sha256(content).hexdigest()


class Builder:
    def __init__(self, rules, read, state):
        self.rules, self.read, self.state = rules, read, state
        self.errors = {}
        self._begin()

    def _begin(self):
        self.errors.clear()
        self._status, self._sources, self._stack, self._cycle = {}, {}, [], None

    def build(self, targets):
        self.errors = {}
        self._begin()
        for target in targets:
            if target in self.rules:
                self._ensure(target)
            else:
                self._source(target)
        return self._status

    def output(self, name):
        return base64.b64decode(self.state[name]['output'])

    def _source(self, name):
        if name not in self._sources:
            try:
                self._sources[name] = self.read(name)
            except KeyError as error:
                self._sources[name] = error
        found = self._sources[name]
        if isinstance(found, KeyError):
            raise found
        return found

    def _input(self, name):
        if name not in self.rules:
            return self._source(name)
        if self._ensure(name) in ('failed', 'skipped'):
            raise _InputFailed(name)
        return self.output(name)

    def _ensure(self, name):
        if name in self._status:
            return self._status[name]
        if name in self._stack:
            chain = self._stack[self._stack.index(name):] + [name]
            self._cycle = CycleError(' -> '.join(chain))
            raise self._cycle
        self._stack.append(name)
        try:
            status = 'cached' if self._fresh(name) else self._run(name)
        finally:
            self._stack.pop()
        self._status[name] = status
        return status

    def _fresh(self, name):
        record = self.state.get(name)
        if record is None or record['version'] != self.rules[name].version:
            return False
        for needed, digest in record['inputs']:
            try:
                if _digest(self._input(needed)) != digest:
                    return False
            except (KeyError, _InputFailed):
                return False
        return True

    def _run(self, name):
        self.state.pop(name, None)
        inputs, broken = {}, []

        def need(wanted):
            try:
                content = self._input(wanted)
            except _InputFailed:
                broken.append(wanted)
                raise
            inputs[wanted] = _digest(content)
            return content

        try:
            content = self.rules[name].run(need)
        except Exception as error:
            if self._cycle:
                raise self._cycle
            if broken:
                return 'skipped'
            self.errors[name] = error
            return 'failed'
        if self._cycle:
            raise self._cycle
        if broken:
            return 'skipped'
        self.state[name] = {'version': self.rules[name].version, 'inputs': [list(i) for i in inputs.items()],
                            'output': base64.b64encode(content).decode()}
        return 'built'
