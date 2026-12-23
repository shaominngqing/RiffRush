import { contentEditor } from './content.js';
import { icon } from './icons.js';

const $ = (selector) => document.querySelector(selector);
const esc = (value) =>
  String(value ?? '').replace(
    /[&<>"']/g,
    (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c],
  );
const fmt = (value) => Number(value).toLocaleString('zh-CN');
const score = new Intl.NumberFormat('zh-CN', { minimumFractionDigits: 1, maximumFractionDigits: 1 });
const dateTime = (ms) =>
  ms
    ? new Intl.DateTimeFormat('zh-CN', {
        month: '2-digit',
        day: '2-digit',
        hour: '2-digit',
        minute: '2-digit',
        hourCycle: 'h23',
        timeZone: 'Asia/Shanghai',
      }).format(ms)
    : '未记录';
const pages = {
  overview: ['运营总览', 'grid'],
  users: ['玩家管理', 'users'],
  rooms: ['对局记录', 'game'],
  themes: ['歌单管理', 'disc'],
  suggestions: ['搜索推荐', 'search'],
  artist: ['推荐歌手', 'users'],
  album: ['推荐专辑', 'note'],
  directories: ['分类与地区', 'layers'],
  config: ['客户端配置', 'sliders'],
};
const kinds = { all: '综合搜索', artist: '歌手搜索', album: '专辑搜索', playlist: '歌单搜索' };
const phases = {
  lobby: '等待加入',
  loading: '准备中',
  playing: '答题中',
  reveal: '揭晓中',
  finished: '已完成',
  aborted: '已中止',
};
const describe = {
  artist: '维护发现页的精选歌手和挑战地区。',
  album: '维护发现页的精选专辑和推荐顺序。',
  directories: '维护歌单分类、艺人榜地区和展示顺序。',
  config: '管理首页、精选歌单推荐位和客户端默认选项。',
  users: '按昵称或玩家 ID 查找账户，查看战绩和编辑资料。',
  rooms: '查看单人挑战与好友房的进度、参与玩家和得分。',
  themes: '维护发现页的歌单信息、展示顺序和上架状态。',
  suggestions: '按搜索入口维护推荐词，排列顺序与客户端展示顺序一致。',
};
let signedIn = false,
  page = 'overview',
  days = 7,
  pageNumber = 1,
  query = '',
  status = 'all';
let themes = [],
  suggestions = [],
  featured,
  searchTimer,
  toastTimer,
  revision = 0,
  detailVersion = 0;
let setupToken = new URLSearchParams(location.hash.slice(1)).get('setup') || '';

function toast(message) {
  clearTimeout(toastTimer);
  $('#toast').textContent = message;
  $('#toast').hidden = false;
  toastTimer = setTimeout(() => ($('#toast').hidden = true), 3200);
}
function connection(ok) {
  $('#connection').textContent = ok ? '已连接服务' : '连接异常';
  $('#connection').classList.toggle('off', !ok);
}
async function api(path, method = 'GET', data) {
  const response = await fetch('./' + path, {
    method,
    credentials: 'same-origin',
    headers: data === undefined ? {} : { 'Content-Type': 'application/json' },
    body: data === undefined ? undefined : JSON.stringify(data),
  }).catch(() => {
    connection(false);
    throw new Error('无法连接服务，请检查网络并重试');
  });
  if (response.status === 401 && signedIn) showAuth(false);
  connection(response.status < 500);
  const result = await response.json().catch(() => {
    connection(false);
    throw new Error('服务未返回有效数据，请检查后台接口或稍后重试');
  });
  if (!response.ok) throw new Error(result.message || '请求失败，请重试');
  return result;
}
function brand() {
  return '<div class="brand"><img src="./mark.svg" alt=""><b>RiffRush</b></div>';
}
function passwordField(title, name, isNew = false) {
  return (
    '<label class="field">' +
    title +
    '<span class="password-box"><input name="' +
    name +
    '" type="password" required maxlength="128" ' +
    (isNew ? 'minlength="10" autocomplete="new-password"' : 'autocomplete="current-password"') +
    '><button type="button" class="icon-btn" data-eye aria-label="显示密码">' +
    icon('eye', 17) +
    '</button></span></label>'
  );
}
function formError(form, msg) {
  const area = form.querySelector('.error');
  area.textContent = msg;
  area.hidden = !msg;
}
const errorLine = '<p class="error" role="alert" hidden></p>';
function onSubmit(form, action) {
  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    const button = form.querySelector('[type=submit]');
    if (button.disabled) return;
    button.disabled = true;
    formError(form, '');
    try {
      await action(new FormData(form));
    } catch (error) {
      formError(form, error.message);
    } finally {
      button.disabled = false;
    }
  });
}
function art(coverUrl) {
  return (
    '<div class="feature-art" aria-hidden="true"><div class="record"></div>' +
    (coverUrl ? '<img class="sleeve" src="' + esc(coverUrl) + '" alt="">' : '') +
    '</div>'
  );
}
function showAuth(setup) {
  signedIn = false;
  revision++;
  detailVersion++;
  if ($('#detail').open) $('#detail').close();
  $('#view').replaceChildren();
  $('#shell').hidden = true;
  $('#auth').hidden = false;
  $('#auth').innerHTML =
    '<section class="auth-card"><div class="auth-poster">' +
    art('./covers/quiz-mp3.webp') +
    brand() +
    '<div><h2>音乐运营工作台</h2><p>RiffRush 管理后台</p></div></div><div class="auth-form"><h1>' +
    (setup ? '设置管理员密码' : '登录管理后台') +
    '</h1><p>' +
    (setup ? '首次使用，请设置至少 10 个字符的密码。' : '输入管理员密码以访问应用数据和玩家资料。') +
    '</p><form class="form">' +
    (setup && !setupToken
      ? '<label class="field">首次设置凭证<input required name="token" autocomplete="off" placeholder="来自服务启动日志"></label>'
      : '') +
    passwordField(setup ? '新密码' : '管理员密码', 'password', setup) +
    (setup ? passwordField('确认密码', 'confirm', true) : '') +
    errorLine +
    '<button type="submit" class="primary">' +
    (setup ? '设置密码并进入' : '登录') +
    icon('arrow', 16) +
    '</button></form></div></section>';
  const form = $('#auth form');
  form.querySelector('input').focus();
  onSubmit(form, async (data) => {
    const password = data.get('password');
    if (setup && password !== data.get('confirm')) throw new Error('两次输入的密码不同');
    await api(
      setup ? 'setup' : 'login',
      'POST',
      setup ? { password, token: setupToken || data.get('token') } : { password },
    );
    await enter();
  });
}
document.addEventListener('click', (event) => {
  const eye = event.target.closest('[data-eye]');
  if (!eye) return;
  const input = eye.previousElementSibling,
    visible = input.type === 'password';
  input.type = visible ? 'text' : 'password';
  eye.innerHTML = icon(visible ? 'eyeOff' : 'eye', 17);
  eye.setAttribute('aria-label', visible ? '隐藏密码' : '显示密码');
});
function nav(keys) {
  return keys
    .map(
      (key) =>
        '<a href="#' +
        key +
        '" title="' +
        pages[key][0] +
        '" aria-label="' +
        pages[key][0] +
        '">' +
        icon(pages[key][1]) +
        '<span>' +
        pages[key][0] +
        '</span></a>',
    )
    .join('');
}
$('#workspace').innerHTML = nav(['overview', 'users', 'rooms']);
$('#content-nav').innerHTML = nav(['themes', 'artist', 'album', 'suggestions', 'directories', 'config']);
$('.admin-avatar').innerHTML = icon('sliders');
$('.brand-mini').innerHTML = icon('layers', 16);
$('#logout').innerHTML = icon('exit', 17);
$('#refresh').innerHTML = icon('refresh', 15) + '刷新数据';
$('#logout').onclick = async () => {
  try {
    await api('logout', 'POST');
    showAuth(false);
  } catch (e) {
    toast(e.message);
  }
};
$('#account').onclick = () => {
  detailVersion++;
  openModal(
    '修改管理员密码',
    '<form class="form">' +
      passwordField('当前密码', 'current') +
      passwordField('新密码（至少 10 个字符）', 'password', true) +
      passwordField('确认新密码', 'confirm', true) +
      errorLine +
      actions('保存新密码') +
      '</form>',
  );
  onSubmit($('#detail form'), async (data) => {
    if (data.get('password') !== data.get('confirm')) throw new Error('两次输入的新密码不同');
    await api('password', 'POST', { current: data.get('current'), password: data.get('password') });
    $('#detail').close();
    toast('管理员密码已更新');
  });
};
function coverPath(source) {
  if (!source) return '';
  if (/^https:\/\//.test(source)) return source;
  const file = /^asset:assets\/(?:theme_art|playlist_art)\/([\w-]+\.webp)$/.exec(source);
  return file ? './covers/' + file[1] : '';
}
function cover(source) {
  const url = coverPath(source);
  return url
    ? '<img class="cover" alt="" src="' + esc(url) + '" loading="lazy">'
    : '<span class="music-icon">' + icon('note', 17) + '</span>';
}
function avatar(index) {
  return (
    '<span class="avatar" aria-hidden="true" style="background-position:' +
    (index % 6) * 20 +
    '% ' +
    (Math.floor(index / 6) * 100) / 3 +
    '%"></span>'
  );
}
function badge(label, tone) {
  return '<span class="badge ' + tone + '">' + esc(label) + '</span>';
}
function phaseBadge(phase) {
  return badge(phases[phase] ?? phase, phase === 'finished' ? 'ok' : phase === 'aborted' ? 'muted' : 'live');
}
function empty(message) {
  return '<div class="empty">' + icon('disc', 25) + esc(message) + '</div>';
}
function table(headers, rows, message) {
  if (!rows.length) return empty(message);
  return (
    '<div class="table-wrap"><table><thead><tr>' +
    headers.map((h) => '<th scope="col">' + h + '</th>').join('') +
    '</tr></thead><tbody>' +
    rows.join('') +
    '</tbody></table></div>'
  );
}
function roomTable(rows, message = '暂无对局记录，玩家开局后会在这里显示') {
  return table(
    ['挑战专场', '模式', '参与人数', '状态', '最近更新', ''],
    rows.map(
      (r) =>
        '<tr><td><button class="name-cell" data-room="' +
        esc(r.id) +
        '">' +
        (r.artwork
          ? cover(r.artwork)
          : '<span class="music-icon">' + icon(r.multiplayer ? 'users' : 'note', 17) + '</span>') +
        '<span>' +
        esc(r.title) +
        '<small>' +
        (r.multiplayer ? '好友对战' : '单人挑战') +
        '</small></span></button></td><td>' +
        (r.mode === 'classic' ? '经典抢答' : '片段猜歌') +
        '</td><td>' +
        r.players +
        ' 人</td><td>' +
        phaseBadge(r.phase) +
        '</td><td>' +
        dateTime(r.changedAt) +
        '</td><td><button class="icon-btn table-action" data-room="' +
        esc(r.id) +
        '" aria-label="查看对局">' +
        icon('next', 15) +
        '</button></td></tr>',
    ),
    message,
  );
}
function segments(options, current, attribute) {
  return (
    '<div class="segment">' +
    options
      .map(
        ([value, label]) =>
          '<button ' +
          attribute +
          '="' +
          value +
          '" aria-pressed="' +
          (String(current) === String(value)) +
          '">' +
          label +
          '</button>',
      )
      .join('') +
    '</div>'
  );
}
function chart(data) {
  const max = Math.max(3, ...data.flatMap((r) => [r.games, r.players]));
  const step = Math.ceil(max / 3),
    top = step * 3;
  const bars = data
    .map((r) => {
      const label = r.date + '，' + r.games + ' 场对局，' + r.players + ' 位玩家';
      return (
        '<button class="bars" aria-label="' +
        label +
        '"><i class="bar-games" style="height:' +
        (r.games / top) * 100 +
        '%"></i><i class="bar-players" style="height:' +
        (r.players / top) * 100 +
        '%"></i><span class="chart-tooltip">' +
        r.date.slice(5) +
        '<br>' +
        r.games +
        ' 场对局 / ' +
        r.players +
        ' 位玩家</span></button>'
      );
    })
    .join('');
  return (
    '<div class="chart" aria-label="按日统计"><div class="axis">' +
    [top, step * 2, step, 0].map((n) => '<span>' + n + '</span>').join('') +
    '</div><div class="plot">' +
    bars +
    '</div><div class="ticks">' +
    data
      .map(
        (r, i) =>
          '<span>' +
          (data.length === 7 || i % 6 === 0 || i === data.length - 1
            ? r.date.slice(5).replace('-', '/').replace(/^0/, '')
            : '') +
          '</span>',
      )
      .join('') +
    '</div></div>'
  );
}
function overview(data) {
  featured = data.featured;
  const cards = [
    ['users', '', '累计玩家', data.stats.users, 'users', 'violet'],
    ['rooms', '', '累计对局', data.stats.games, 'game', 'mint'],
    ['rooms', 'active', '进行中对局', data.stats.active, 'activity', 'peach'],
    ['themes', 'listed', '已上架歌单', data.stats.listed, 'disc', 'blue'],
  ];
  const total = data.trend.reduce((n, r) => n + r.games, 0);
  return (
    '<div class="metrics">' +
    cards
      .map(
        ([key, filter, label, value, glyph, color]) =>
          '<button class="metric" data-nav="' +
          key +
          '" data-filter="' +
          filter +
          '"><span class="tile ' +
          color +
          '">' +
          icon(glyph, 23) +
          '</span><span><small>' +
          label +
          '</small><b>' +
          fmt(value) +
          '</b></span></button>',
      )
      .join('') +
    '</div>' +
    '<div class="overview-middle"><section class="panel"><div class="section-head"><div><h2>对局趋势</h2><p>近 ' +
    days +
    ' 天共 ' +
    fmt(total) +
    ' 场对局</p></div>' +
    segments(
      [
        [7, '7 天'],
        [30, '30 天'],
      ],
      days,
      'data-days',
    ) +
    '</div><div class="legend"><span><i class="bar-games"></i>对局数</span><span><i class="bar-players"></i>参与玩家</span></div>' +
    chart(data.trend) +
    '</section><button class="feature" ' +
    (featured ? 'data-theme="' + esc(featured.id) + '"' : 'data-nav="themes"') +
    '>' +
    art(coverPath(featured?.artwork)) +
    '<span class="feature-label">' +
    icon('disc', 16) +
    '发现页首位歌单</span><div class="feature-foot"><div><h2>' +
    esc(featured?.title ?? '暂无上架歌单') +
    '</h2><p class="meta">' +
    (featured ? '收录 ' + featured.tracks + ' 首曲目' : '前往歌单管理上架') +
    '</p></div><span class="feature-open">' +
    icon('arrow', 15) +
    '</span></div></button></div>' +
    '<section class="panel table-panel"><div class="section-head"><h2>最近对局</h2><button class="text-btn" data-nav="rooms">查看全部 ' +
    icon('arrow', 15) +
    '</button></div>' +
    roomTable(data.recent) +
    '</section>'
  );
}
function pager(count, size) {
  const pagesCount = Math.max(1, Math.ceil(count / size));
  return (
    '<div class="pager"><span>共 ' +
    fmt(count) +
    ' 条</span><button class="icon-btn" aria-label="上一页" data-page="-1" ' +
    (pageNumber <= 1 ? 'disabled' : '') +
    '>' +
    icon('prev', 15) +
    '</button><span>' +
    pageNumber +
    ' / ' +
    pagesCount +
    '</span><button class="icon-btn" aria-label="下一页" data-page="1" ' +
    (pageNumber >= pagesCount ? 'disabled' : '') +
    '>' +
    icon('next', 15) +
    '</button></div>'
  );
}
const filters = {
  rooms: [
    ['all', '全部'],
    ['active', '进行中'],
    ['finished', '已完成'],
    ['aborted', '已中止'],
  ],
  themes: [
    ['all', '全部'],
    ['listed', '已上架'],
    ['hidden', '未上架'],
  ],
};
function listShell() {
  const placeholders = { users: '搜索昵称或玩家 ID', rooms: '搜索专场名称或对局 ID', themes: '搜索歌单名称或 ID' };
  return (
    '<section class="panel table-panel"><div class="section-head"><h2>' +
    { users: '玩家列表', rooms: '全部对局', themes: '主题歌单' }[page] +
    '</h2>' +
    (page === 'themes' ? '<button class="primary" data-new-theme>新建歌单</button>' : '') +
    '</div><div class="tools"><label class="searchbox">' +
    icon('search', 17) +
    '<input id="search" type="search" maxlength="100" aria-label="' +
    placeholders[page] +
    '" placeholder="' +
    placeholders[page] +
    '" value="' +
    esc(query) +
    '"></label><div id="filters">' +
    (filters[page] ? segments(filters[page], status, 'data-status') : '') +
    '</div></div><div id="results" aria-live="polite"></div></section>'
  );
}
function themeResults() {
  const key = query.trim().toLowerCase();
  const rows = themes.filter(
    (t) =>
      (status === 'all' || !!t.listed === (status === 'listed')) &&
      (t.title.toLowerCase().includes(key) || t.id.toLowerCase().includes(key)),
  );
  const size = 15;
  pageNumber = Math.min(pageNumber, Math.max(1, Math.ceil(rows.length / size)));
  const body = table(
    ['歌单', '来源', '收录曲目', '展示顺序', '状态', ''],
    rows
      .slice((pageNumber - 1) * size, pageNumber * size)
      .map(
        (t) =>
          '<tr><td><button class="name-cell" data-theme="' +
          esc(t.id) +
          '">' +
          cover(t.artwork) +
          '<span>' +
          esc(t.title) +
          '<small>' +
          esc(t.id) +
          '</small></span></button></td><td>' +
          (t.source === 'curated' ? '精选题单' : '分类榜单') +
          '</td><td>' +
          t.tracks +
          ' 首</td><td>' +
          t.position +
          '</td><td>' +
          badge(t.listed ? '已上架' : '未上架', t.listed ? 'ok' : 'muted') +
          '</td><td><button class="text-btn" data-theme="' +
          esc(t.id) +
          '">编辑</button></td></tr>',
      ),
    '没有符合条件的歌单',
  );
  return body + pager(rows.length, size);
}
async function listResults(version) {
  const target = $('#results');
  if (page === 'themes') {
    target.innerHTML = themeResults();
    return;
  }
  const params = new URLSearchParams({ q: query, page: pageNumber });
  if (page === 'rooms') params.set('status', status);
  const data = await api('data/' + page + '?' + params);
  if (version !== revision) return;
  const body =
    page === 'rooms'
      ? roomTable(data.rows, '没有符合条件的对局')
      : table(
          ['玩家', '玩家 ID', '加入时间', '完赛次数', ''],
          data.rows.map(
            (u) =>
              '<tr><td><button class="name-cell" data-user="' +
              esc(u.uid) +
              '">' +
              avatar(u.avatar) +
              esc(u.nickname) +
              '</button></td><td>' +
              esc(u.uid) +
              '</td><td>' +
              dateTime(u.joinedAt) +
              '</td><td>' +
              fmt(u.finished) +
              '</td><td><button class="text-btn" data-user="' +
              esc(u.uid) +
              '">查看资料</button></td></tr>',
          ),
          '没有符合条件的玩家',
        );
  target.innerHTML = body + pager(data.total, data.pageSize);
}
function suggestionCards() {
  return (
    '<div class="suggest-grid">' +
    Object.entries(kinds)
      .map(
        ([key, label]) =>
          '<section class="panel"><div class="section-head"><h2>' +
          label +
          '</h2><button class="text-btn" data-group="' +
          key +
          '">' +
          icon('edit', 15) +
          '编辑</button></div><div class="chips">' +
          (suggestions
            .filter((s) => s.kind === key)
            .map((s) => '<span class="chip">' + esc(s.term) + '</span>')
            .join('') || '暂无推荐词') +
          '</div></section>',
      )
      .join('') +
    '</div>'
  );
}
async function loadPage(onlyRows = false) {
  clearTimeout(searchTimer);
  const version = ++revision;
  $('#refresh').disabled = true;
  if (!onlyRows) $('#view').innerHTML = '<p class="status-box" role="status">正在读取数据…</p>';
  try {
    if (page === 'overview') {
      const data = await api('data/overview?days=' + days);
      if (version !== revision) return;
      $('#view').innerHTML = overview(data);
      $('#subtitle').textContent =
        new Intl.DateTimeFormat('zh-CN', { dateStyle: 'full', timeZone: 'Asia/Shanghai' }).format(data.now) +
        '　·　更新于 ' +
        dateTime(data.now).split(' ').pop();
    } else if (['artist', 'album', 'directories', 'config'].includes(page)) {
      const html = await content.page(page);
      if (version === revision) $('#view').innerHTML = html;
    } else if (page === 'suggestions') {
      const data = await api('data/suggestions');
      if (version !== revision) return;
      suggestions = data.rows;
      $('#view').innerHTML = suggestionCards();
    } else {
      if (!onlyRows) {
        if (page === 'themes') {
          const data = await api('data/themes');
          if (version !== revision) return;
          themes = data.rows;
        }
        $('#view').innerHTML = listShell();
      }
      await listResults(version);
    }
  } catch (e) {
    if (version === revision)
      (onlyRows && $('#results') ? $('#results') : $('#view')).innerHTML =
        '<div class="status-box">' + esc(e.message) + ' <button class="text-btn" data-retry>重新加载</button></div>';
  } finally {
    if (version === revision) $('#refresh').disabled = false;
  }
}
let nextFilter = '';
function route() {
  if (!signedIn) return;
  detailVersion++;
  const name = location.hash.slice(1);
  page = Object.hasOwn(pages, name) ? name : 'overview';
  status = nextFilter || 'all';
  nextFilter = '';
  query = '';
  pageNumber = 1;
  if ($('#detail').open) $('#detail').close();
  $('#crumb').textContent = $('#heading').textContent = pages[page][0];
  $('#subtitle').textContent = describe[page] ?? '';
  document.title = pages[page][0] + ' · RiffRush 管理后台';
  document.querySelectorAll('aside nav a').forEach((a) => {
    if (a.hash === '#' + page) a.setAttribute('aria-current', 'page');
    else a.removeAttribute('aria-current');
  });
  window.scrollTo(0, 0);
  return loadPage();
}
async function enter() {
  if (setupToken) {
    history.replaceState(null, '', location.pathname + location.search);
    setupToken = '';
  }
  signedIn = true;
  $('#auth').hidden = true;
  $('#auth').replaceChildren();
  $('#shell').hidden = false;
  await route();
}
window.addEventListener('hashchange', route);
$('#refresh').onclick = () => loadPage();
$('#view').addEventListener('input', (event) => {
  if (event.target.hasAttribute('data-pick-filter')) {
    const q = event.target.value.trim().toLowerCase(),
      rows = [...document.querySelectorAll('[data-match]')];
    rows.forEach((b) => (b.hidden = !b.dataset.match.includes(q)));
    $('[data-no-picks]').hidden = rows.some((b) => !b.hidden);
    return;
  }
  if (event.target.id !== 'search') return;
  query = event.target.value;
  pageNumber = 1;
  revision++;
  clearTimeout(searchTimer);
  if (page === 'themes') {
    $('#results').innerHTML = themeResults();
    $('#refresh').disabled = false;
  } else searchTimer = setTimeout(() => loadPage(true), 180);
});
const dialog = $('#detail');
let dirty = false;
function actions(label) {
  return (
    '<div class="actions"><button class="quiet" type="button" data-close>取消</button><button type="submit" class="primary">' +
    label +
    '</button></div>'
  );
}
function openModal(title, body) {
  dirty = false;
  $('#dialog-body').innerHTML =
    '<div class="modal-head"><h2 id="dialog-title" tabindex="-1">' +
    esc(title) +
    '</h2><button class="icon-btn" aria-label="关闭" data-close>' +
    icon('close', 17) +
    '</button></div>' +
    body;
  if (!dialog.open) dialog.showModal();
  $('#dialog-title').focus();
}
function closeModal() {
  if (!dirty || window.confirm('放弃尚未保存的修改？')) dialog.close();
}
dialog.addEventListener('input', (event) => {
  if (event.target.closest('form') && event.target.matches('[name], form')) dirty = true;
});
dialog.addEventListener('cancel', (event) => {
  event.preventDefault();
  closeModal();
});
dialog.addEventListener('close', () => {
  detailVersion++;
  dirty = false;
  $('#dialog-body').replaceChildren();
});
dialog.addEventListener('click', (event) => {
  if (event.target.closest('[data-close]')) closeModal();
  if (event.target === dialog) {
    const rect = dialog.getBoundingClientRect();
    if (
      event.clientX < rect.left ||
      event.clientX > rect.right ||
      event.clientY < rect.top ||
      event.clientY > rect.bottom
    )
      closeModal();
  }
});
async function saved(message) {
  dialog.close();
  toast(message);
  await loadPage();
}
const content = contentEditor({
  api,
  esc,
  cover,
  openModal,
  onSubmit,
  actions,
  errorLine,
  saved,
  toast,
  current: () => detailVersion,
});
async function userDetails(id) {
  const token = detailVersion;
  const { profile: p, stats, recent } = await api('data/users/' + encodeURIComponent(id));
  if (token !== detailVersion || !signedIn) return;
  const identity =
    '<div class="profile-head">' +
    avatar(p.avatar) +
    '<div><strong>' +
    esc(p.nickname) +
    '</strong><p class="tiny-id">' +
    esc(p.uid) +
    '</p></div></div>';
  openModal(
    '玩家资料',
    identity +
      '<div class="mini-stats">' +
      [
        ['累计完赛', stats.finished],
        ['最高得分', stats.best == null ? '—' : score.format(stats.best)],
        ['导入歌单', stats.imports],
      ]
        .map(([k, v]) => '<div><small>' + k + '</small><b>' + v + '</b></div>')
        .join('') +
      '</div><p class="form-hint">加入时间　' +
      (p.joinedAt ? new Date(p.joinedAt).toLocaleString('zh-CN', { timeZone: 'Asia/Shanghai' }) : '未记录') +
      '</p><h3 class="history">最近完赛</h3><div class="history">' +
      (recent
        .map(
          (r) =>
            '<p><span>' +
            esc(r.setTitle || '音乐挑战') +
            '</span><strong>' +
            score.format(r.score) +
            ' 分</strong></p>',
        )
        .join('') || '<p class="muted">这位玩家还没有完赛记录</p>') +
      '</div><div class="actions"><button id="edit-profile" class="primary">' +
      icon('edit', 15) +
      '编辑资料</button></div>',
  );
  $('#edit-profile').onclick = () => {
    openModal(
      '编辑玩家资料',
      '<form class="form"><label class="field">玩家昵称<input required maxlength="16" name="nickname" value="' +
        esc(p.nickname) +
        '"></label><div><p class="field-label">玩家头像</p><div class="avatar-picks">' +
        Array.from(
          { length: 24 },
          (_, i) =>
            '<label><input aria-label="头像 ' +
            (i + 1) +
            '" type="radio" name="avatar" value="' +
            i +
            '" ' +
            (p.avatar === i ? 'checked' : '') +
            '>' +
            avatar(i) +
            '</label>',
        ).join('') +
        '</div></div>' +
        errorLine +
        actions('保存资料') +
        '</form>',
    );
    onSubmit($('#detail form'), async (data) => {
      await api('data/users/' + encodeURIComponent(id), 'PUT', {
        nickname: data.get('nickname'),
        avatar: Number(data.get('avatar')),
      });
      await saved('玩家资料已更新');
    });
  };
}
async function roomDetails(id) {
  const token = detailVersion;
  const { room: r, players } = await api('data/rooms/' + encodeURIComponent(id));
  if (token !== detailVersion || !signedIn) return;
  openModal(
    '对局详情',
    '<div class="profile-head">' +
      cover(r.artwork) +
      '<div><strong>' +
      esc(r.title) +
      '</strong><p class="tiny-id">' +
      esc(r.id) +
      '</p></div></div><div class="row-between"><span>' +
      (r.multiplayer ? '好友对战' : '单人挑战') +
      ' · ' +
      (r.mode === 'classic' ? '经典抢答' : '片段猜歌') +
      '</span>' +
      phaseBadge(r.phase) +
      '</div><p class="form-hint history">创建于 ' +
      dateTime(r.createdAt) +
      '　更新于 ' +
      dateTime(r.changedAt) +
      '</p><h3>参与玩家</h3><div class="history">' +
      (players
        .map(
          (p) =>
            '<p><span>' +
            avatar(p.avatar) +
            esc(p.nickname) +
            '</span><strong>' +
            score.format(p.score) +
            ' 分</strong></p>',
        )
        .join('') || '<p class="muted">房内没有保留玩家记录</p>') +
      '</div>',
  );
}
function editGroup(key) {
  openModal(
    '编辑' + kinds[key] + '推荐词',
    '<form class="form"><label class="field">推荐词<textarea rows="8" name="terms" placeholder="每行一个推荐词">' +
      esc(
        suggestions
          .filter((s) => s.kind === key)
          .map((s) => s.term)
          .join('\n'),
      ) +
      '</textarea></label><p class="form-hint">每行一个，按从上到下的顺序展示。删除一行即可移除该词。</p>' +
      errorLine +
      actions('保存推荐词') +
      '</form>',
  );
  onSubmit($('#detail form'), async (data) => {
    await api('data/suggestions/' + key, 'PUT', {
      terms: String(data.get('terms'))
        .split('\n')
        .map((s) => s.trim())
        .filter(Boolean),
    });
    await saved('搜索推荐词已更新');
  });
}
$('#view').addEventListener('click', async (event) => {
  const b = event.target.closest('button');
  if (!b) return;
  const d = b.dataset;
  detailVersion++;
  try {
    if (d.nav) {
      nextFilter = d.filter || '';
      location.hash = d.nav;
    } else if (d.days) {
      days = Number(d.days);
      await loadPage();
    } else if (d.status) {
      status = d.status;
      pageNumber = 1;
      $('#filters').innerHTML = segments(filters[page], status, 'data-status');
      await loadPage(true);
    } else if (d.page) {
      pageNumber += Number(d.page);
      await loadPage(true);
    } else if (d.room) await roomDetails(d.room);
    else if (d.user) await userDetails(d.user);
    else if (d.theme || 'newTheme' in d) await content.theme(d.theme);
    else if (d.addPick) await content.addPick(d.addPick);
    else if (d.pick) await content.editPick(d.kind, d.pick);
    else if (d.directory) await content.directory(d.directory, d.key);
    else if ('config' in d) await content.config();
    else if (d.names) await content.names(d.names);
    else if (d.group) editGroup(d.group);
    else if ('retry' in d) await loadPage();
  } catch (e) {
    if (signedIn) toast(e.message);
  }
});
async function init() {
  try {
    const session = await api('session');
    if (session.authenticated) await enter();
    else showAuth(session.setup);
  } catch (e) {
    $('#auth').hidden = false;
    $('#auth').innerHTML =
      '<div class="status-box">' + esc(e.message) + ' <button id="reconnect" class="text-btn">重新连接</button></div>';
    $('#reconnect').onclick = init;
  }
}
init();
