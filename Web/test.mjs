// What the shared browser test (BBCGameKit/Web/test.mjs) needs to know about this game.
const set = (which, value = 0) => `webGame.game.test_set(${which}, ${value})`, get = which => `webGame.game.test_state(${which})`;
export default {
  // How far Imogen must have walked, in the game's units.
  stepRight: 30, stickRight: 40,
  // F8 offers only KEYS and JOYSTICK, though the mouse works the icons and pages whichever is chosen.
  mouse: false,
  // 1 to 4 are Imogen's forms, so P must pause and not 2. They are tried below.
  numberKeys: [],
  // There is no score to make or initials to type. This is tried instead of firing.
  async play({ js, key, tap, click, shoot, check, open, sleep }) {
    const changes = await js(get(1));
    await tap('Digit2', '2');
    check('2 makes a cat, for one change', await js(get(0)) === 1 && await js(get(1)) === changes - 1);
    await tap('Digit3', '3');
    check('3 makes a monkey', await js(get(0)) === 2);

    // The password page: a letter, a number and a click.
    await tap('F7', 'F7');
    await js('window.testHold = true'); await shoot('chambers'); await js('window.testHold = false');
    await tap('KeyC', 'c'); await tap('Enter', 'Enter');
    check('password C goes to chamber 13', await js(get(2)) === 13);
    await tap('F7', 'F7'); await tap('Digit4', '4'); await tap('Enter', 'Enter');
    check('typing 4 goes to chamber 4', await js(get(2)) === 4);
    await tap('F7', 'F7'); await click(250, 768 - 768 * 0.585 - 5);
    check('clicking BALLOONACY goes to chamber 1', await js(get(2)) === 1);

    // A held Space keeps the duck in the air.
    await js(set(0, 16)); await tap('Digit4', '4');
    check('4 makes a duck in chamber 16', await js(get(0)) === 3);
    const ground = await js(get(8));
    await js(`new Promise(done => { let n = 0; const press = repeat => dispatchEvent(new KeyboardEvent('keydown', { code: 'Space', key: ' ', repeat }));
      press(false); const t = setInterval(() => { press(true); if (++n === 14) { clearInterval(t); done(); } }, 80); })`);
    const up = await js(get(8));
    await js("dispatchEvent(new KeyboardEvent('keyup', { code: 'Space', key: ' ' }))");
    check('holding Space keeps the duck flying', up > ground + 40, ground.toFixed(0) + ' to ' + up.toFixed(0));

    // The last chamber, solved by the duck: up past the end of the top ledge to the spell, back, and over the gate to the arch.
    await js(set(0, 16)); await js(set(1, 3));
    const flown = await js(`(() => {
      window.testHold = true;
      const g = webGame.game, key = (c, on) => g.game_key(c, on ? 1 : 0, 0);
      for (const [x, high, near] of [[393, 40, 8], [393, 372, 8], [560, 368, 12], [393, 368, 6], [393, 240, 6], [560, 200, 12], [582, 32, 8]]) {
        for (let i = 0; i < 1500 && g.test_state(4) === 1; i++) {
          const dx = x - g.test_state(7), dy = high - g.test_state(8);
          if (Math.abs(dx) < near && Math.abs(dy) < 26) break;
          key(124, dx > near / 2); key(123, dx < -near / 2);
          key(49, false); if (dy > 6 && i % 5 === 0) key(49, true);
          webGame.step(1 / 60);
        }
      }
      for (const c of [123, 124, 49]) key(c, false);
      for (let i = 0; i < 150; i++) webGame.step(1 / 60);
      return g.test_state(4) + ' at ' + [g.test_state(7), g.test_state(8)].map(Math.round);
    })()`);
    check('finishing chamber 16 ends the quest', flown.startsWith('3'), flown);
    await shoot('victory'); await js('window.testHold = false');
    check('the clear is saved', /"clearedLevels":\[16\]/.test(await js("localStorage.getItem('imogen./saves/Imogen/progress.json')") ?? ''));

    // Save, move on, and load, also after the page has been closed.
    const command = k => js(`dispatchEvent(new KeyboardEvent('keydown', { code: 'Key${k.toUpperCase()}', key: '${k}', ctrlKey: true, cancelable: true }))`);
    await js(set(0, 14)); await tap('Digit2', '2');
    const left = await js(get(1));
    check('Ctrl+S is the game\'s, not the browser\'s', await command('s') === false);
    check('Ctrl+F is still the browser\'s', await command('f') === true);
    await js(set(0, 2));
    await command('l');
    check('Ctrl+L loads the saved place', await js(get(2)) === 14 && await js(get(1)) === left);
    await open();
    await command('l');
    check('which is still there after reloading', await js(get(2)) === 14 && await js(get(1)) === left, left + ' changes');
    await js(set(0, 1));
    await sleep(200);
  },
  // In chamber 1, where Imogen starts on open ground.
  steady: `${set(0, 1)}`,
  // Changing form rumbles.
  rumble: 'pad.buttons[6].value = 1; pad.buttons[1].value = 1; webGame.step(1/60); pad.buttons[1].value = 0; pad.buttons[6].value = 0',
  // Every frame of the forty minutes: each chamber in turn, in every form, picking up, using and dropping whatever is there.
  keepGoing: `if (g.test_state(4) === 1) {
    if (i % 900 === 450) g.test_set(0, 1 + (i / 900 | 0) % 16);
    if (i % 210 === 100) press(18 + (i / 210 | 0) % 4);
    if (i % 70 === 30) press(14);
    if (i % 310 === 300) press(12);
    if (i % 160 === 50) { g.game_key(i % 320 === 50 ? 126 : 125, 1, 0); }
    if (i % 160 === 120) { g.game_key(126, 0, 0); g.game_key(125, 0, 0); }
    if (i % 1300 === 700) press(4);
    if (i % 9000 === 8000) press(103);
  }`,
};
