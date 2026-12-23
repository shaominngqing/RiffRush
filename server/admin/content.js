import { icon } from './icons.js';

export function contentEditor({ api, esc, cover, openModal, onSubmit, actions, errorLine, saved, current }) {
  const $ = (s) => document.querySelector(s);
  const call = (path, method, data) => api('data/' + path, method, data);
  const option = (value, label, selected) =>
    `<option value="${esc(value)}" ${value === selected ? 'selected' : ''}>${esc(label)}</option>`;
  const field = (label, name, value, attrs = 'required maxlength="100"') =>
    `<label class="field">${label}<input name="${name}" value="${esc(value)}" ${attrs}></label>`;
  const select = (label, name, choices, value) =>
    `<label class="field">${label}<select name="${name}">${choices.map(([key, label]) => option(key, label, value)).join('')}</select></label>`;
  const rankField = (value) => field('展示顺序', 'position', value, 'type="number" required min="0" max="999999"');
  const keyOf = (r) => r.storefront + ':' + r.id;
  const localKey = (r) => r.id;
  function writeForm(title, body, label, submit, wide = false) {
    openModal(title, `<form class="form ${wide ? 'wide-form' : ''}">${body}${errorLine}${actions(label)}</form>`);
    onSubmit($('#detail form'), submit);
  }
  function removeAction(label, confirmText, path) {
    const b = $('#content-remove');
    const error = b.form.querySelector('.error');
    b.onclick = async () => {
      if (!window.confirm(confirmText)) return;
      b.disabled = true;
      try {
        await call(path, 'DELETE');
        await saved(label);
      } catch (e) {
        error.hidden = false;
        error.textContent = e.message;
        b.disabled = false;
      }
    };
  }
  const danger = (label) => `<button type="button" class="danger" id="content-remove">${label}</button>`;
  const regionChoices = (opts) => opts.regions.map((r) => [r.code, r.name + ' · ' + r.code]);
  // A picker keeps the editorial order separate from the search results.
  function picker(host, rows, selected, key, label) {
    host.innerHTML =
      '<div class="pick-layout"><section><label class="field">查找可选内容<input type="search" placeholder="输入名称、艺人或 ID"></label><div class="pick-list candidates"></div></section><section><strong class="pick-count"></strong><div class="pick-list chosen"></div></section></div>';
    const input = host.querySelector('input'),
      candidates = host.querySelector('.candidates'),
      chosen = host.querySelector('.chosen');
    const byKey = new Map(rows.map((r) => [key(r), r]));
    function refresh() {
      const q = input.value.trim().toLowerCase();
      const remaining = rows.filter(
        (r) => !selected.includes(key(r)) && (label(r) + ' ' + key(r)).toLowerCase().includes(q),
      );
      candidates.innerHTML =
        remaining
          .slice(0, 35)
          .map((r) => `<button type="button" data-add="${esc(key(r))}"><span>${esc(label(r))}</span><b>＋</b></button>`)
          .join('') || '<p>没有匹配项</p>';
      host.querySelector('.pick-count').textContent = '已选 ' + selected.length + ' 项';
      chosen.innerHTML =
        selected
          .map(
            (k, i) =>
              `<div class="pick-item"><span>${i + 1}. ${esc(byKey.has(k) ? label(byKey.get(k)) : k)}</span><button type="button" aria-label="上移" data-shift="-1" data-i="${i}" ${i === 0 ? 'disabled' : ''}>↑</button><button type="button" aria-label="下移" data-shift="1" data-i="${i}" ${i === selected.length - 1 ? 'disabled' : ''}>↓</button><button type="button" aria-label="移除" data-remove="${i}">×</button></div>`,
          )
          .join('') || '<p>从左侧选择内容</p>';
    }
    input.oninput = refresh;
    input.onkeydown = (e) => {
      if (e.key === 'Enter' && !e.isComposing) e.preventDefault();
    };
    host.onclick = (e) => {
      const b = e.target.closest('button');
      if (!b) return;
      const d = b.dataset;
      if (d.add) selected.push(d.add);
      else if (d.shift) {
        const i = Number(d.i);
        selected.splice(i + Number(d.shift), 0, selected.splice(i, 1)[0]);
      } else if (d.remove !== undefined) selected.splice(Number(d.remove), 1);
      refresh();
      host.closest('form').dispatchEvent(new Event('input', { bubbles: true }));
    };
    refresh();
    return refresh;
  }
  async function theme(id) {
    const here = current();
    const [opts, t, library] = await Promise.all([
      call('editor/options'),
      id
        ? call('themes/' + encodeURIComponent(id))
        : Promise.resolve({
            title: '',
            description: '',
            artwork: '',
            position: 100,
            listed: 0,
            categories: [],
            storefront: 'CN',
            source: 'curated',
            tracks: [],
          }),
      call('recordings'),
    ]);
    if (current() !== here) return;
    const trackKeys = t.tracks.map(keyOf),
      original = trackKeys.join('|'),
      isCurated = t.source === 'curated';
    const libraryRows = library.rows;
    const imageOptions = opts.covers
      .map((url) => option(url, url.split('/').pop().replace('.webp', ''), t.artwork))
      .join('');
    const body = `<div class="form-split">${field('歌单名称', 'title', t.title)}${rankField(t.position)}</div>
      <label class="field">简介<textarea name="description" maxlength="500">${esc(t.description)}</textarea></label>
      <div class="form-split">${id ? `<p class="form-hint">目录地区　${esc(t.storefront)}<br>歌单 ID　${esc(id)}</p>` : select('目录地区', 'storefront', regionChoices(opts), 'CN')}
      <label class="field">封面<input name="artwork" list="known-covers" maxlength="1800" placeholder="选内置封面，或填写 HTTPS 图片地址" value="${esc(t.artwork)}"><datalist id="known-covers">${imageOptions}</datalist></label></div>
      <fieldset><legend>歌单分类</legend><div class="chips">${opts.categories.map((c) => `<label class="check-chip"><input type="checkbox" name="categories" value="${esc(c.id)}" ${t.categories.includes(c.id) ? 'checked' : ''}>${esc(c.title)}</label>`).join('') || '尚未建立分类'}</div></fieldset>
      ${
        isCurated
          ? `<fieldset><legend>曲目与顺序</legend><div id="track-picker"></div><details class="import-options"><summary>从 Apple 专辑或歌手导入曲库</summary>
        <div class="import-row"><select aria-label="来源类型" id="source-kind"><option value="album">专辑</option><option value="artist">歌手</option></select>
        <select aria-label="来源地区" id="source-region">${regionChoices(opts)
          .map(([k, v]) => option(k, v, t.storefront))
          .join('')}</select>
        <input id="source-id" aria-label="Apple 目录 ID" placeholder="Apple 目录数字 ID"><button class="quiet" type="button" id="import-records">导入录音</button></div><p class="form-hint" id="import-msg" role="status"></p></details></fieldset>`
          : '<p class="form-hint">分类榜单的曲目由 Apple 更新。</p>'
      }
      <label class="check-line"><input type="checkbox" name="listed" ${t.listed ? 'checked' : ''}>在发现页上架</label>${id ? danger('删除这张歌单') : ''}`;
    writeForm(
      id ? '编辑歌单' : '新建歌单',
      body,
      '保存歌单',
      async (data) => {
        const payload = {
          title: data.get('title'),
          description: data.get('description'),
          artwork: data.get('artwork'),
          position: Number(data.get('position')),
          listed: data.has('listed'),
          categories: data.getAll('categories'),
        };
        if (isCurated && (!id || original !== trackKeys.join('|')))
          payload.tracks = trackKeys.map((k) => {
            const [storefront, id] = k.split(':');
            return { storefront, id };
          });
        if (!id) payload.storefront = data.get('storefront');
        await call('themes' + (id ? '/' + encodeURIComponent(id) : ''), id ? 'PUT' : 'POST', payload);
        await saved('歌单已保存');
      },
      true,
    );
    if (id)
      removeAction(
        '歌单已删除',
        `删除「${t.title}」？发现页、推荐位和旧收藏将无法再打开这张歌单，已完成的对局记录保留。`,
        'themes/' + encodeURIComponent(id),
      );
    if (isCurated) {
      const label = (r) => r.title + ' · ' + r.artist + ' · ' + r.storefront;
      picker($('#track-picker'), libraryRows, trackKeys, keyOf, label);
      $('#import-records').onclick = async (e) => {
        const b = e.currentTarget,
          msg = $('#import-msg'),
          host = $('#track-picker');
        const id = $('#source-id').value.trim();
        if (!/^\d+$/.test(id)) {
          msg.textContent = '请输入 Apple 目录数字 ID';
          return;
        }
        b.disabled = true;
        msg.textContent = '正在读取该地区的录音…';
        try {
          const { tracks } = await call('recordings/import', 'POST', {
            source: 'itunes',
            kind: $('#source-kind').value,
            storefront: $('#source-region').value,
            id,
          });
          const indexed = new Set(libraryRows.map(keyOf));
          for (const r of tracks) if (!indexed.has(keyOf(r))) libraryRows.push(r);
          picker(host, libraryRows, trackKeys, keyOf, label);
          msg.textContent = '已读取 ' + tracks.length + ' 首录音，可按歌名或艺人加入歌单。';
        } catch (err) {
          msg.textContent = err.message;
        } finally {
          b.disabled = false;
        }
      };
      $('#source-id').onkeydown = (e) => {
        if (e.key !== 'Enter' || e.isComposing) return;
        e.preventDefault();
        $('#import-records').click();
      };
    }
  }

  const kindText = { artist: '歌手', album: '专辑' };
  function picksPage(kind, rows) {
    const what = kindText[kind];
    return `<section class="panel"><div class="section-head"><div><h2>精选${what}</h2><p>${rows.length} 个推荐专场，按客户端展示顺序排列</p></div><button class="primary" data-add-pick="${kind}">添加${what}</button></div>
      <label class="searchbox">${icon('search', 16)}<input type="search" data-pick-filter placeholder="查找当前推荐" aria-label="查找当前推荐"></label><div class="roster">${rows.map((r, i) => `<button class="roster-item" data-pick="${esc(keyOf(r))}" data-kind="${kind}" data-match="${esc((r.title + ' ' + (r.subtitle || '') + ' ' + r.id).toLowerCase())}"><small>${i + 1}</small>${cover(r.artwork)}<span><strong>${esc(r.title)}</strong><small>${esc(r.subtitle || r.storefront)} · ${r.playableCount ?? '待核验'} 首</small></span>${icon('edit', 15)}</button>`).join('')}</div><p class="form-hint" data-no-picks ${rows.length ? 'hidden' : ''}>没有匹配的推荐</p></section>`;
  }
  async function addPick(kind) {
    const here = current(),
      [opts, existing] = await Promise.all([call('editor/options'), call('picks/' + kind)]);
    if (current() !== here) return;
    const what = kindText[kind];
    openModal(
      '添加推荐' + what,
      `<div class="form"><div class="form-split">${field('名称或目录 ID', 'term', '', 'autocomplete="off"')}${select('Apple 目录地区', 'storefront', regionChoices(opts), 'HK')}</div>
      <div class="row-between"><span class="form-hint">先查本地目录，也可搜索 Apple。</span><button class="quiet" id="apple-search">搜索 Apple</button></div>
      <div id="pick-options" class="lookup-list" aria-live="polite"></div></div>`,
    );
    const results = $('#pick-options'),
      input = $('#detail [name=term]'),
      region = $('#detail [name=storefront]');
    let seq = 0,
      timer;
    const used = new Set(existing.rows.map((r) => (kind === 'artist' ? r.id : keyOf(r))));
    async function search(online) {
      const version = ++seq;
      results.textContent = '正在搜索…';
      try {
        const args = new URLSearchParams({
          kind,
          q: input.value.trim(),
          storefront: region.value,
          online: online ? '1' : '0',
        });
        const { rows } = await call('pick-search?' + args);
        if (seq !== version) return;
        results.innerHTML =
          rows
            .map((r) => {
              const exists = used.has(kind === 'artist' ? r.id : keyOf(r));
              return `<button class="candidate" data-id="${esc(r.id)}" data-region="${esc(r.storefront)}" ${exists ? 'disabled' : ''}>${cover(r.artwork)}<span><strong>${esc(r.title)}</strong><small>${esc(r.subtitle || '')} ${esc(r.storefront)} · ${esc(r.id)}</small></span><b>${exists ? '已推荐' : '添加'}</b></button>`;
            })
            .join('') || '<p class="form-hint">没有匹配项，可切换地区或搜索 Apple。</p>';
      } catch (e) {
        if (seq === version) results.textContent = e.message;
      }
    }
    input.oninput = () => {
      seq++;
      clearTimeout(timer);
      timer = setTimeout(() => search(false), 160);
    };
    region.onchange = () => search(false);
    $('#apple-search').onclick = () => {
      clearTimeout(timer);
      search(true);
    };
    results.onclick = async (e) => {
      const b = e.target.closest('button');
      if (!b) return;
      b.disabled = true;
      b.lastElementChild.textContent = '核验中…';
      try {
        await call('picks/' + kind, 'POST', { id: b.dataset.id, storefront: b.dataset.region });
        await saved('已添加推荐' + what);
      } catch (err) {
        b.disabled = false;
        b.lastElementChild.textContent = '重试';
        let msg = results.parentElement.querySelector('.error');
        if (!msg) {
          msg = document.createElement('p');
          msg.className = 'error';
          results.before(msg);
        }
        msg.textContent = err.message;
      }
    };
    await search(false);
  }
  async function editPick(kind, key) {
    const here = current(),
      { rows } = await call('picks/' + kind);
    if (current() !== here) return;
    const index = rows.findIndex((r) => keyOf(r) === key),
      r = rows[index];
    if (!r) throw new Error('推荐已被移除，请刷新');
    writeForm(
      '编辑推荐' + kindText[kind],
      field('展示名称', 'title', r.title) +
        (kind === 'album' ? field('专辑艺人', 'subtitle', r.subtitle) : '') +
        field('图片地址', 'artwork', r.artwork ?? '', 'type="url" placeholder="HTTPS 图片地址" maxlength="1800"') +
        field('推荐位置', 'rank', index + 1, `type="number" min="1" max="${rows.length}" required`) +
        danger('移出推荐名单'),
      '保存推荐',
      async (data) => {
        await call('picks/' + kind, 'PUT', {
          id: r.id,
          storefront: r.storefront,
          title: data.get('title'),
          artwork: data.get('artwork'),
          rank: Number(data.get('rank')),
          subtitle: data.get('subtitle') || '',
        });
        await saved('推荐已更新');
      },
    );
    removeAction(
      '已移出推荐',
      `将「${r.title}」移出推荐名单？`,
      'picks/' + kind + '?' + new URLSearchParams({ id: r.id, storefront: r.storefront }),
    );
  }

  function directoriesPage(opts) {
    const section = (label, which, rows) =>
      `<section class="panel"><div class="section-head"><h2>${label}</h2><button class="text-btn" data-directory="${which}" data-key="">新增</button></div><div class="directory-rows">${rows.map((r) => `<button data-directory="${which}" data-key="${esc(r.id || r.code)}"><strong>${esc(r.title || r.name)}</strong><small>${esc(r.code || '')}　顺序 ${r.position}</small>${icon('edit', 14)}</button>`).join('')}</div></section>`;
    return (
      '<div class="suggest-grid">' +
      section('歌单分类', 'category', opts.categories) +
      section('榜单地区', 'region', opts.regions) +
      '</div>'
    );
  }
  async function directory(which, key) {
    const here = current(),
      opts = await call('editor/options');
    if (current() !== here) return;
    const cat = which === 'category',
      row = (cat ? opts.categories : opts.regions).find((r) => (r.id || r.code) === key) || { position: 10 };
    writeForm(
      (key ? '编辑' : '新增') + (cat ? '歌单分类' : '榜单地区'),
      (cat
        ? ''
        : field(
            '地区代码',
            'code',
            row.code || '',
            'required pattern="[A-Z]{2}" maxlength="2" placeholder="例如 JP" ' + (key ? 'readonly' : ''),
          )) +
        field('名称', 'title', row.title || row.name || '') +
        rankField(row.position) +
        (cat && key ? danger('删除分类') : ''),
      '保存',
      async (data) => {
        const position = Number(data.get('position')),
          title = data.get('title');
        if (cat)
          await call('categories' + (key ? '/' + encodeURIComponent(key) : ''), key ? 'PUT' : 'POST', {
            title,
            position,
          });
        else await call('regions', 'PUT', { code: data.get('code'), name: title, position });
        await saved('目录已更新');
      },
    );
    if (cat && key)
      removeAction(
        '分类已删除',
        `删除「${row.title}」分类？歌单保留，此分类标签将被移除。`,
        'categories/' + encodeURIComponent(key),
      );
  }

  function configPage(cfg, opts) {
    const s = cfg.settings;
    const names = new Map(opts.themes.map((t) => [t.id, t.title + (t.listed ? '' : '（未上架）')]));
    const group = (label, ids) =>
      `<section class="panel"><div class="section-head"><h2>${label}</h2><button class="text-btn" data-config>编辑</button></div><div class="chips">${ids.map((id) => `<span class="chip">${esc(names.get(id) || id)}</span>`).join('') || '未选择歌单'}</div></section>`;
    return `<section class="panel config-summary"><div class="section-head"><div><h2>首页与默认设置</h2><p>通过公开配置接口提供给游戏客户端</p></div><button class="primary" data-config>编辑配置</button></div>
      <h3>${esc(s.homeTitle)}</h3><p>${esc(s.homeSubtitle)}</p><div class="chips"><span class="chip">歌手地区　${esc(s.artistRegion)}</span><span class="chip">${s.defaultMode === 'classic' ? '经典抢答' : '片段猜歌'} · 片段 ${s.clipSeconds} 秒</span></div></section>
      <div class="suggest-grid">${group('首页精选歌单', cfg.placements.home)}${group('搜索空页面歌单', cfg.placements.search)}</div>`;
  }
  async function config() {
    const here = current(),
      [cfg, opts] = await Promise.all([call('client-config'), call('editor/options')]);
    if (current() !== here) return;
    const s = cfg.settings,
      picks = cfg.placements;
    writeForm(
      '编辑客户端配置',
      `<div class="form-split">${field('首页标语', 'homeBadge', s.homeBadge)}${field('首页标题', 'homeTitle', s.homeTitle)}</div>
    ${field('首页副标题', 'homeSubtitle', s.homeSubtitle, 'maxlength="250"')}${field('首页图片', 'homeArtwork', s.homeArtwork, 'type="url" placeholder="留空使用客户端内置封面" maxlength="1800"')}
    ${field('搜索框提示', 'searchHint', s.searchHint)}<div class="form-split">${select(
      '发现默认栏目',
      'defaultTab',
      [
        ['playlists', '歌单'],
        ['artists', '歌手'],
        ['albums', '专辑'],
      ],
      s.defaultTab,
    )}
    ${select('歌手榜默认地区', 'artistRegion', regionChoices(opts), s.artistRegion)}
    ${field('中文搜索首选商店', 'chineseMarket', s.chineseMarket, 'required pattern="[A-Z]{2}" maxlength="2"')}${field('其他搜索首选商店', 'otherMarket', s.otherMarket, 'required pattern="[A-Z]{2}" maxlength="2"')}
    ${select(
      '默认玩法',
      'defaultMode',
      [
        ['classic', '经典抢答'],
        ['snippet', '片段猜歌'],
      ],
      s.defaultMode,
    )}${field('默认片段秒数', 'clipSeconds', s.clipSeconds, 'type="number" min="1" max="10" required')}</div>
    <div class="form-split">${select(
      '默认排行榜',
      'boardScope',
      [
        ['global', '全部榜单'],
        ['artist', '歌手榜单'],
        ['album', '专辑榜单'],
        ['playlist', '歌单榜单'],
      ],
      s.boardScope,
    )}${select(
      '默认榜单周期',
      'boardPeriod',
      [
        ['all', '全部时间'],
        ['week', '本周'],
        ['day', '今日'],
      ],
      s.boardPeriod,
    )}
    ${field('综合搜索每组展示条数', 'searchGroupLimit', s.searchGroupLimit, 'type="number" min="1" max="40" required')}${field('分类搜索展示条数', 'searchResultLimit', s.searchResultLimit, 'type="number" min="1" max="40" required')}</div>
    <fieldset><legend>首页精选歌单</legend><div id="home-picks"></div></fieldset><fieldset><legend>搜索空页面歌单</legend><div id="search-picks"></div></fieldset>`,
      '保存配置',
      async (data) => {
        const fields = Object.fromEntries(data);
        for (const key of ['clipSeconds', 'searchGroupLimit', 'searchResultLimit']) fields[key] = Number(fields[key]);
        await call('client-config', 'PUT', { settings: fields, placements: picks });
        await saved('客户端配置已保存');
      },
      true,
    );
    for (const key of ['home', 'search'])
      picker(
        $('#' + key + '-picks'),
        opts.themes,
        picks[key],
        localKey,
        (r) => r.title + (r.listed ? '' : '（未上架）'),
      );
  }
  const wordGroups = { theme: '主题词', music: '音乐词', place: '地点词' };
  async function names(kind) {
    const here = current(),
      { rows } = await call('nickname-terms');
    if (current() !== here) return;
    writeForm(
      '编辑昵称' + wordGroups[kind],
      `<label class="field">每行一个词，单词最多 4 个字符<textarea name="words" rows="9">${esc(
        rows
          .filter((r) => r.kind === kind)
          .map((r) => r.term)
          .join('\n'),
      )}</textarea></label>`,
      '保存词库',
      async (data) => {
        const terms = String(data.get('words'))
          .split('\n')
          .map((t) => t.trim())
          .filter(Boolean);
        await call('nickname-terms/' + kind, 'PUT', { terms });
        await saved('昵称词库已更新');
      },
    );
  }
  async function page(name) {
    if (name === 'directories') return directoriesPage(await call('editor/options'));
    if (name === 'config') {
      const [cfg, opts] = await Promise.all([call('client-config'), call('editor/options')]);
      return (
        configPage(cfg, opts) +
        `<section class="panel names-panel"><div class="section-head"><div><h2>游客昵称词库</h2><p>用于生成新玩家昵称和重名建议</p></div></div><div class="chips">${Object.entries(
          wordGroups,
        )
          .map(([k, v]) => `<button class="quiet" data-names="${k}">${v}</button>`)
          .join('')}</div></section>`
      );
    }
    return picksPage(name, (await call('picks/' + name)).rows);
  }
  return { page, theme, addPick, editPick, directory, config, names };
}
