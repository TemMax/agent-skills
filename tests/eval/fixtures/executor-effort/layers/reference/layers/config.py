import copy
import re

TOKEN = re.compile(r'\$\$\{|\$\{([^}]*)\}')


class ConfigError(Exception):
    pass


def _join(path, key):
    return f'{path}.{key}' if path else str(key)


def _merge(base, over, path):
    out = dict(base)
    for key, value in over.items():
        if key.endswith('+'):
            continue
        if value is None:
            out.pop(key, None)
        elif isinstance(value, dict):
            inherited = out.get(key)
            out[key] = _merge(inherited if isinstance(inherited, dict) else {}, value, _join(path, key))
        else:
            out[key] = copy.deepcopy(value)
    for key, value in over.items():
        if key.endswith('+'):
            plain = key[:-1]
            current = out.get(plain, [])
            if not isinstance(value, list) or not isinstance(current, list):
                raise ConfigError(f'{_join(path, plain)}: cannot append')
            out[plain] = list(current) + copy.deepcopy(value)
    return out


def _resolve(name, sources, chain):
    if name in chain:
        raise ConfigError('cycle: ' + ' -> '.join([*chain, name]))
    if name not in sources:
        raise ConfigError(f'unknown source {name}')
    raw = dict(sources[name])
    parents = raw.pop('extends', None) or []
    merged = {}
    for parent in [parents] if isinstance(parents, str) else parents:
        merged = _merge(merged, _resolve(parent, sources, [*chain, name]), '')
    return _merge(merged, raw, '')


class _Interpolator:
    def __init__(self, tree, env):
        self.tree, self.env = tree, env
        self.active = []

    def value(self, node, path):
        if path in self.active:
            raise ConfigError(f'{path}: reference cycle')
        self.active.append(path)
        try:
            if isinstance(node, dict):
                return {k: self.value(v, _join(path, k)) for k, v in node.items()}
            if isinstance(node, list):
                return [self.value(v, _join(path, i)) for i, v in enumerate(node)]
            return self.text(node, path) if isinstance(node, str) else node
        finally:
            self.active.pop()

    def text(self, text, path):
        whole = TOKEN.fullmatch(text)
        if whole and whole.group(1) is not None and whole.group(1).startswith('ref:'):
            return self.ref(whole.group(1)[4:], path)
        return TOKEN.sub(lambda m: self.token(m, path), text)

    def token(self, match, path):
        body = match.group(1)
        if body is None:
            return '${'
        if body.startswith('ref:'):
            value = self.ref(body[4:], path)
            if isinstance(value, (dict, list)):
                raise ConfigError(f'{path}: cannot insert a container into text')
            return str(value)
        name, separator, default = body.partition(':-')
        if name in self.env:
            return self.env[name]
        if separator:
            return default
        raise ConfigError(f'{path}: {name} is not set')

    def ref(self, target, path):
        node = self.tree
        for part in target.split('.'):
            if isinstance(node, dict) and part in node:
                node = node[part]
            elif isinstance(node, list) and part.isascii() and part.isdigit() and int(part) < len(node):
                node = node[int(part)]
            else:
                raise ConfigError(f'{path}: unknown reference {target}')
        try:
            return self.value(node, target)
        except ConfigError as error:
            if 'cycle' in str(error):
                raise ConfigError(f'{path}: reference cycle through {target}') from error
            raise


def load(name, sources, env):
    tree = _resolve(name, sources, [])
    interpolator = _Interpolator(tree, env)
    return {key: interpolator.value(value, key) for key, value in tree.items()}
