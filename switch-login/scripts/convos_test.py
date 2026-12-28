#!/usr/bin/env python3
"""Tests of what convos.py reads and decides. Nothing here starts, types into or stops a chat."""
import json, os, tempfile, unittest
from types import SimpleNamespace
from pathlib import Path
import convos

def chat(login, session, at, **more):
    return {'name': 'NUC - GM', 'shown_name': 'NUC - GM', 'login': login, 'session': session, 'pid': 1, 'cwd': '/x', 'pane': '%1', 'state': 'idle', 'stopped': False,
            'named': True, 'listens': False, 'link': None, 'last_prompt': 'hi', 'last_prompt_at': at, 'goal': None, **more}
def plan(rows, *names, to='second', all=False):
    convos.chats = lambda: rows
    return convos.plan(SimpleNamespace(**{"names": list(names), "all": all, "self": False, "to": to}))

class Convos(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.TemporaryDirectory(); root = Path(self.home.name)
        convos.PROFILES = {'default': root / 'a', 'second': root / 'b'}
        for p in convos.PROFILES.values(): p.mkdir(); (p / '.credentials.json').write_text('{}')
        convos.CONFIG = root / 'config.json'; os.environ.pop('CLAUDE_CODE_SESSION_ID', None)
    def tearDown(self): self.home.cleanup()

    def test_the_name_without_its_emoji_is_the_chat(self):
        for shown in ('NUC - GM', '\U0001F6D1 NUC - GM', '\U0001F39B\uFE0F NUC - GM', '\U0001F451 NUC - GM'): self.assertEqual(convos.bare(shown), 'NUC - GM')
        self.assertEqual(convos.label('\U0001F6D1 NUC - GM'), '\U0001F39B\uFE0F NUC - GM')
        self.assertEqual(convos.label('PC - Aiur', 'stopped'), '\U0001F6D1 PC - Aiur')
        convos.CONFIG.write_text(json.dumps({'convos': {'NUC - GM': {'emoji': '\U0001F3B6'}}})); self.assertEqual(convos.label('NUC - GM'), '\U0001F3B6 NUC - GM')

    def test_the_newest_chat_here_replaces_the_old_one_there(self):
        [step] = plan([chat('default', 'new', '2026-12-28'), chat('second', 'old', '2026-12-20', shown_name='\U0001F6D1 NUC - GM', stopped=True)], '\U0001F39B\uFE0F NUC - GM')
        self.assertEqual((step['source']['session'], step['target']['session'], step['stop'], step['note']), ('new', 'old', [], []))

    def test_a_later_prompt_on_the_other_login_is_said(self):
        [step] = plan([chat('default', 'a', '2026-12-20'), chat('second', 'b', '2026-12-28')], 'NUC - GM')
        self.assertEqual((step['stop'], len(step['note'])), ([], 1))

    def test_nothing_is_typed_into_a_chat_that_is_not_free(self):
        for state in ('busy', 'draft', 'dialog', 'gone', 'no tmux'):
            [step] = plan([chat('default', 'a', '1', state=state)], 'NUC - GM'); self.assertTrue(step['stop'], state)
            [step] = plan([chat('default', 'a', '1'), chat('second', 'b', '0', state=state)], 'NUC - GM'); self.assertTrue(step['stop'], state)

    def test_all_leaves_paused_and_unnamed_chats_alone(self):
        rows = [chat('default', 'a', '1'), chat('default', 'b', '1', name='NUC - Old', stopped=True), chat('default', 'c', '1', name='some task', named=False)]
        self.assertEqual([s['name'] for s in plan(rows, all=True)], ['NUC - GM'])

    def test_two_active_chats_of_one_name_stop_the_switch(self):
        [step] = plan([chat('default', 'a', '1'), chat('default', 'b', '2')], 'NUC - GM'); self.assertTrue(step['stop']); self.assertEqual(step['source']['session'], 'b')

    def test_only_what_a_person_typed_counts_as_a_prompt(self):
        said = lambda text, **k: convos.spoken({'type': 'user', 'message': {'content': text}, **k})
        self.assertEqual(said('go on'), 'go on'); self.assertEqual(said([{'type': 'text', 'text': 'look'}, {'type': 'image'}]), 'look')
        for text in ('<task-notification>x', '<system-reminder>x', '[SYSTEM NOTIFICATION', '<cross-session-message from="x">', ''): self.assertIsNone(said(text), text)
        self.assertIsNone(said('x', isMeta=True)); self.assertIsNone(said([{'type': 'tool_result', 'content': 'x'}]))

    def test_a_goal_counts_until_it_is_met_or_cleared(self):
        file = convos.PROFILES['default'] / 'projects/p/s1.jsonl'; file.parent.mkdir(parents=True)
        goal = lambda **k: json.dumps({'type': 'attachment', 'attachment': {'type': 'goal_status', 'condition': 'ship it', **k}})
        file.write_text(goal(met=False) + '\n'); self.assertEqual(convos.history('s1')['goal'], 'ship it')
        file.write_text(goal(met=False) + '\n' + goal(met=True) + '\n'); self.assertIsNone(convos.history('s1')['goal'])

    def test_the_first_message_names_the_goal_and_what_to_restart(self):
        step = {'name': 'NUC - GM', 'to': 'second', 'source': chat('default', 'a', '2', goal='ship it', listens=True), 'target': None,
                'artifacts': [{'name': 'Design', 'mode': 'files', 'default': 'D', 'second': 'S'}, {'name': 'Held', 'mode': 'files', 'default': 'D', 'second': 'S', 'hold': 'public'}]}
        text = convos.opening(step, 'n1'); self.assertNotIn('\n', text)
        for part in ('ship it', 'Khala', 'n1'): self.assertIn(part, text)

    def test_artifacts_are_the_last_step_and_held_ones_are_left_out(self):
        order, step = [], {'name': 'NUC - GM', 'to': 'second', 'source': chat('default', 'a', '2'), 'target': None,
                           'artifacts': [{'name': 'Design', 'mode': 'files', 'default': 'D', 'second': 'S'}, {'name': 'Held', 'mode': 'files', 'default': 'D', 'second': 'S', 'hold': 'public'}]}
        kept = convos.sync_pages, convos.say
        try:
            convos.sync_pages = lambda step: order.append('pages') or []; convos.say = lambda pane, text, *a, **k: order.append(text) or True
            convos.sync_last(step, '%1')
        finally: convos.sync_pages, convos.say = kept
        self.assertEqual(order[0], 'pages'); self.assertIn('Design', order[1]); self.assertNotIn('Held', order[1])
        self.assertNotIn('Design', convos.opening(step, 'n1'))

if __name__ == '__main__': unittest.main()
