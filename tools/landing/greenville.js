(() => {
  const one = (selector, root = document) => root.querySelector(selector);
  const all = (selector, root = document) => Array.from(root.querySelectorAll(selector));
  const menu = one('#menu');
  const setMenu = open => menu.setAttribute('aria-expanded', String(open));
  menu.hidden = false;
  menu.onclick = () => setMenu(menu.getAttribute('aria-expanded') !== 'true');
  one('#navigation').addEventListener('click', e => {
    if (e.target.closest('a')) setMenu(false);
  });
  document.addEventListener('keydown', e => {
    if (e.key === 'Escape' && menu.getAttribute('aria-expanded') === 'true') {
      setMenu(false);
      menu.focus();
    }
  });
  one('header').addEventListener('focusout', e => {
    if (e.relatedTarget && !e.currentTarget.contains(e.relatedTarget)) setMenu(false);
  });

  const ua = navigator.userAgent;
  const platform = /Android/i.test(ua) ? 'android' :
    /iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 0) ? '' :
    /Windows/.test(ua) ? 'windows' : /Macintosh|Mac OS X/.test(ua) ? 'macos' :
    /Linux|X11/.test(ua) && !/CrOS/.test(ua) ? 'linux' : '';
  const match = platform && one('#dl-' + platform);
  if (match) {
    match.classList.add('suggested');
    match.parentElement.prepend(match);
    one('#hero-download').href = '#' + match.id;
    const hint = document.createElement('strong');
    hint.textContent = 'For this device · ';
    one('.platform p', match).prepend(hint);
  }

  const openSetup = () => { one('#steam-setup').open = true; };
  const followSetupLink = () => { if (location.hash === '#steam-setup') openSetup(); };
  one('a[href="#steam-setup"]')?.addEventListener('click', openSetup);
  window.addEventListener('hashchange', followSetupLink);
  followSetupLink();

  const views = all('.views span');
  const photo = one('.scene > img');
  let scene = 0;
  all('.steps-photo button').forEach(button => {
    button.hidden = false;
    button.onclick = () => {
      scene = (scene + Number(button.dataset.delta) + views.length) % views.length;
      const item = views[scene];
      const base = 'shots/' + item.dataset.file;
      const large = item.dataset.file.startsWith('hero-');
      const width = large ? 1920 : 1280;
      const small = large ? 960 : 720;
      photo.srcset = base + '-' + small + '.jpg ' + small + 'w, ' + base + '.jpg ' + width + 'w';
      photo.src = base + '.jpg';
      photo.alt = item.dataset.description;
      one('.steps-photo span').textContent = item.textContent;
    };
  });

  const dialog = one('dialog');
  if (typeof dialog.showModal === 'function') {
    const close = () => dialog.close();
    one('button', dialog).onclick = close;
    dialog.onclick = e => { if (e.target === dialog) close(); };
    all('a.print').forEach(link => {
      link.addEventListener('click', e => {
        if (e.ctrlKey || e.metaKey || e.shiftKey || e.altKey) return;
        e.preventDefault();
        const image = new Image(1280, 800);
        image.src = link.href;
        image.alt = one('img', link).alt;
        one('figure', dialog).replaceChildren(image);
        dialog.showModal();
      });
    });
  }
  const choices = all('.ways details');
  choices.forEach(item => {
    one('summary', item).addEventListener('click', e => {
      if (item.open && window.matchMedia('(min-width:49.01rem)').matches) e.preventDefault();
    });
    item.addEventListener('toggle', () => {
      if (item.open) choices.forEach(other => { if (other !== item) other.open = false; });
    });
  });
  const wide = window.matchMedia('(min-width:49.01rem)');
  wide.addEventListener('change', () => {
    if (wide.matches && !choices.some(choice => choice.open)) choices[0].open = true;
    if (wide.matches) setMenu(false);
  });

  const tracks = all('.track');
  const record = one('.listening');
  const feedback = one('#player-error');
  tracks.forEach(track => {
    const clip = one('audio', track);
    const button = one('button', track);
    const title = one('h3', track).textContent;
    const label = active => {
      track.classList.toggle('playing', active);
      record.classList.toggle('spinning', tracks.some(row => row.classList.contains('playing')));
      button.setAttribute('aria-label', (active ? 'Pause ' : 'Play ') + title);
    };
    const error = () => {
      label(false);
      const link = document.createElement('a');
      link.href = clip.src;
      link.textContent = 'Open the audio file';
      feedback.replaceChildren('Couldn’t start the preview. ', link);
    };
    clip.addEventListener('playing', () => {
      label(true);
      one('.sleeve img').src = track.dataset.art;
      one('.sleeve span').textContent = title;
    });
    clip.addEventListener('pause', () => label(false));
    clip.addEventListener('ended', () => label(false));
    clip.addEventListener('timeupdate', () => {
      const seconds = clip.ended ? 30 : Math.min(30, Math.max(0, Math.ceil(30 - clip.currentTime)));
      one('.duration', track).textContent = '0:' + String(seconds).padStart(2, '0');
    });
    button.onclick = () => {
      feedback.replaceChildren();
      if (!clip.paused) {
        clip.pause();
        return;
      }
      tracks.forEach(row => {
        const other = one('audio', row);
        if (other !== clip && !other.paused) other.pause();
      });
      clip.play().catch(err => { if (err.name !== 'AbortError') error(); });
    };
    button.hidden = false;
    clip.hidden = true;
  });
  window.addEventListener('pagehide', () => tracks.forEach(row => one('audio', row).pause()));
})();
