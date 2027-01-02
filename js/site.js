(() => {
  const all = (selector, root = document) => [...root.querySelectorAll(selector)];
  const one = (selector, root = document) => root.querySelector(selector);
  const press = (buttons, chosen) =>
    buttons.forEach((button) => button.setAttribute('aria-pressed', String(button === chosen)));
  const english = document.documentElement.lang === 'en';
  const text = (portuguese, translated) => (english ? translated : portuguese);
  const calm = window.matchMedia('(prefers-reduced-motion: reduce)');

  const showScreen = (image, name) => {
    image.srcset = `img/telas/${name}-900.webp 900w, img/telas/${name}-1600.webp 1600w`;
    image.src = `img/telas/${name}-1600.webp`;
  };

  // Cor de destaque e tema da tela inicial
  const home = one('#tela-inicio');
  const colors = all('.cor');
  const themes = all('.tema');
  let color = 'coral';
  let theme = 'claro';
  const root = document.documentElement;
  const modes = all('.modo');
  // Barra flutuante: idioma, tema e cores
  const popSwitch = one('.doca-pop');
  const themeSwitch = one('.doca-tema');
  let mode = root.dataset.coresApp === 'menos' ? 'menos' : 'tchan';
  const updateHome = () => {
    showScreen(home, `inicio-${theme}-${color}${mode === 'menos' ? '-menos' : ''}`);
    home.alt = text(
      `Tela inicial do Music Time no tema ${theme}, com a música tocando, a fila e as escolhas rápidas`,
      `Music Time home screen in the ${theme === 'claro' ? 'light' : 'dark'} theme, with the song playing, the queue and quick picks`
    );
  };
  colors.forEach((button) => button.addEventListener('click', () => {
    color = button.dataset.cor;
    root.dataset.corApp = color;
    root.style.setProperty('--destaque', button.style.getPropertyValue('--cor').trim());
    press(colors, button);
    updateHome();
    if (mode === 'menos') updateScreens();
  }));
  themes.forEach((button) => button.addEventListener('click', () => {
    setTheme(button.dataset.tema);
    save('music-time-tema', theme);
  }));
  // "Dar um tchan": ligado, cada card tem a sua cor; desligado, tons da cor escolhida
  function setMode(value) {
    mode = value;
    if (mode === 'menos') root.dataset.coresApp = 'menos';
    else delete root.dataset.coresApp;
    modes.forEach((button) => button.setAttribute('aria-pressed', String(button.dataset.modo === mode)));
    popSwitch.setAttribute('aria-checked', String(mode === 'tchan'));
    updateHome();
    updateScreens();
  }
  popSwitch.addEventListener('click', () => {
    setMode(mode === 'menos' ? 'tchan' : 'menos');
    save('music-time-cores', mode);
  });
  themeSwitch.addEventListener('click', () => {
    setTheme(theme === 'escuro' ? 'claro' : 'escuro');
    save('music-time-tema', theme);
  });
  modes.forEach((button) => button.addEventListener('click', () => {
    setMode(button.dataset.modo);
    save('music-time-cores', mode);
  }));
  // O tema vale para a página inteira e fica guardado para a próxima visita
  function setTheme(value) {
    theme = value;
    if (theme === 'escuro') document.documentElement.dataset.temaPagina = 'escuro';
    else delete document.documentElement.dataset.temaPagina;
    one('meta[name="theme-color"]').content = theme === 'escuro' ? '#2B2620' : '#F4F0E8';
    press(themes, themes.find((button) => button.dataset.tema === theme));
    themeSwitch.setAttribute('aria-label', theme === 'escuro' ? themeSwitch.dataset.paraClaro : themeSwitch.dataset.paraEscuro);
    updateHome();
    updateScreens();
  }
  // As outras telas do app têm um par escuro, com "-escuro" no nome
  function updateScreens() {
    all('main img[srcset*="img/telas/"]').forEach((image) => {
      const name = image.getAttribute('srcset').match(/telas\/([\w-]+?)(?:-escuro)?(?:-(?:coral|ambar|verde|turquesa|azul|indigo|violeta|rosa)-menos)?-900\.webp/)[1];
      // A comparação com a 3.0 fala das cores: fica sempre colorida
      if (image.closest('[data-comparar]')) {
        if (name !== 'biblioteca-3-0') showScreen(image, themed(name));
      } else showScreen(image, screenName(name));
    });
  }
  function themed(name) {
    return theme === 'escuro' ? `${name}-escuro` : name;
  }
  function screenName(name) {
    return mode === 'menos' && name !== 'vinil' ? `${themed(name)}-${color}-menos` : themed(name);
  }
  if (root.dataset.temaPagina === 'escuro') setTheme('escuro');
  if (mode === 'menos') setMode('menos');

  // Mixes: filtro e setas
  const row = one('#mixes');
  const filters = all('.filtro');
  filters.forEach((button) => button.addEventListener('click', () => {
    const type = button.dataset.filtro;
    all('[data-tipo]', row).forEach((card) => { card.hidden = type !== 'Todos' && card.dataset.tipo !== type; });
    row.scrollLeft = 0;
    press(filters, button);
  }));
  all('[data-passar]').forEach((button) => button.addEventListener('click', () => {
    const direction = Number(button.dataset.passar);
    const card = one('[data-tipo]:not([hidden])', row);
    const step = card.offsetWidth + 20;
    const end = row.scrollWidth - row.clientWidth;
    const visible = row.clientWidth - 2 * parseFloat(getComputedStyle(row).paddingLeft);
    let left = row.scrollLeft + direction * step * Math.max(1, Math.floor((visible + 20) / step));
    if (direction > 0 && row.scrollLeft >= end - 4) left = 0;
    if (direction < 0 && row.scrollLeft <= 4) left = end;
    row.scrollTo({ left: Math.max(0, Math.min(end, left)), behavior: calm.matches ? 'auto' : 'smooth' });
  }));

  // Disco do dia
  const albums = [
    { type: text('Álbum do dia', 'Album of the day'), title: 'Golden Hour', artist: 'Northbound · 2018', why: text('Na sua biblioteca há 2 anos, nunca tocado', 'In your library for 2 years, never played'), background: 'var(--yp, #F2A53A)', ink: '#14110F', cover: 'golden-hour' },
    { type: text('Sorteio', 'Random pick'), title: 'Bedroom Beats', artist: 'Paper Satellites · 2024', why: text('Chegou em outubro, ainda inédito', 'Arrived in October, still unheard'), background: 'var(--lp, #B7A2FF)', ink: 'var(--li, #1D1240)', cover: 'bedroom-beats' },
    { type: text('Sorteio', 'Random pick'), title: 'Sol de Verão', artist: 'Sol & Mar · 2025', why: text('Adicionado em novembro, ainda inédito', 'Added in November, still unheard'), background: 'var(--ap, #FF5B4A)', ink: '#14110F', cover: 'sol-de-verao' }
  ];
  const card = one('[data-album]');
  let album = 0;
  one('#sortear').addEventListener('click', () => {
    album = (album + 1) % albums.length;
    const next = albums[album];
    card.style.setProperty('--fundo', next.background);
    card.style.setProperty('--tinta', next.ink);
    all('[data-capa]', card).forEach((image) => { image.src = `${text('', '../')}img/capas/${next.cover}.webp`; });
    one('[data-album-tipo]', card).textContent = next.type;
    one('[data-album-titulo]', card).textContent = next.title;
    one('[data-album-artista]', card).textContent = next.artist;
    one('[data-album-motivo]', card).textContent = next.why;
  });

  // Destaques da 5.1.0: modelos de capa e playlist gerada
  const show = (items, chosen) => items.forEach((item, index) => item.toggleAttribute('hidden', index !== chosen));
  const covers = all('[data-capa-playlist]');
  let cover = 0;
  one('#outra-capa').addEventListener('click', () => {
    cover = (cover + 1) % covers.length;
    show(covers, cover);
    show(all('[data-modelo]'), cover);
  });
  const bases = all('[data-base]');
  bases.forEach((button, index) => button.addEventListener('click', () => {
    press(bases, button);
    show(all('[data-lista]'), index);
  }));

  // Telas do app
  const screens = [
    ['biblioteca', text('Tudo o que você tem, numa página só.', 'Everything you have, on a single page.'), text('Página Biblioteca, com cards de músicas, álbuns, anos, gêneros e artistas', 'Library page, with cards for songs, albums, years, genres and artists')],
    ['albuns', text('Os que chegaram agora vêm primeiro.', 'The latest arrivals come first.'), text('Página Álbuns, com os recém-chegados em cards coloridos', 'Albums page, with the latest arrivals in colored cards')],
    ['artista', text('A discografia inteira e quanto dela você já ouviu.', 'The whole discography, and how much of it you have heard.'), text('Página da artista fictícia Lina Vale', 'Page of the fictional artist Lina Vale')],
    ['generos', text('O gênero com mais músicas ganha o card maior.', 'The genre with the most songs gets the biggest card.'), text('Página Gêneros, com cards de tamanhos diferentes', 'Genres page, with cards of different sizes')],
    ['playlists', text('As suas e as que o app monta sozinho.', 'Yours, and the ones the app builds by itself.'), text('Página Playlists, com as automáticas e as favoritas', 'Playlists page, with the automatic ones and the favorites')],
    ['estatisticas', text('O que você ouviu, quando ouviu e o que está subindo.', 'What you played, when you played it and what is on the rise.'), text('Página Estatísticas, com reproduções e artista mais ouvido', 'Statistics page, with plays and the most played artist')]
  ];
  const tabs = all('.aba');
  tabs.forEach((button) => button.addEventListener('click', () => {
    const [name, caption, alt] = screens[Number(button.dataset.tela)];
    const image = one('[data-tela-imagem]');
    showScreen(image, screenName(name));
    image.alt = alt;
    one('[data-tela-titulo]').textContent = button.textContent.trim();
    one('[data-tela-texto]').textContent = caption;
    press(tabs, button);
  }));
  all('[data-trocar]').forEach((arrow) => arrow.addEventListener('click', () => {
    const current = tabs.findIndex((tab) => tab.getAttribute('aria-pressed') === 'true');
    tabs[(current + Number(arrow.dataset.trocar) + tabs.length) % tabs.length].click();
  }));

  // Tocando agora: o disco sai da capa ao tocar e volta ao pausar. É só visual, sem som.
  const vinyl = one('[data-vinil]');
  const length = 120;
  let second = 48;
  let clock = 0;
  const setPlaying = (playing) => {
    vinyl.dataset.vinil = playing ? 'tocando' : 'pausado';
    one('[data-tocar-nome]').textContent = playing ? text('Pausar', 'Pause') : text('Tocar', 'Play');
    clearInterval(clock);
    if (playing) clock = setInterval(() => { second = (second + 1) % length; showTime(); }, 1000);
  };
  const showTime = () => {
    one('[data-tempo]').textContent = `${Math.floor(second / 60)}:${String(second % 60).padStart(2, '0')}`;
    one('[data-progresso]').style.width = `${(second / length) * 100}%`;
  };
  const toggle = () => setPlaying(vinyl.dataset.vinil !== 'tocando');
  all('[data-tocar], .vinil .capa, .disco').forEach((item) => item.addEventListener('click', toggle));
  setPlaying(true);

  // Comparação entre as versões
  one('#comparar').addEventListener('input', (event) => {
    one('[data-comparar]').style.setProperty('--corte', `${event.target.value}%`);
  });

  // Apoio pelo PayPal: sem link válido, a seção fica escondida no site publicado
  const support = one('#apoiar');
  const button = one('[data-paypal]');
  const link = (window.MUSIC_TIME_SITE?.paypal?.[english ? 'en' : 'pt'] ?? '').trim();
  const valid = /^https:\/\/(www\.)?(paypal\.com|paypal\.me)\/\S+$/.test(link);
  const published = window.location.hostname.endsWith('.github.io');
  const visible = valid || !published;
  support.hidden = !visible;
  all('[data-apoiar]').forEach((item) => { item.hidden = !visible; });
  if (valid) {
    button.href = link;
  } else {
    button.removeAttribute('href');
    button.setAttribute('aria-disabled', 'true');
    one('[data-paypal-nota]').textContent = text('Prévia: o link do PayPal ainda não foi colocado.', 'Preview: the PayPal link is not set yet.');
  }

  // Idioma: guarda a escolha e convida quem usa o navegador em outra língua
  const languages = all('[data-idioma]');
  const saved = read('music-time-idioma');
  languages.forEach((item) => item.addEventListener('click', () => save('music-time-idioma', item.dataset.idioma)));
  // A barra flutuante só aparece depois que os botões de tema e cores do topo saem da tela
  new IntersectionObserver(([entry]) => {
    document.querySelector('.doca').toggleAttribute('data-visivel', !entry.isIntersecting);
  }, { rootMargin: '0px 0px 1000000px 0px' }).observe(document.querySelector('.chaves'));

  // Trocar de idioma pela barra mantém a seção em que a pessoa está
  one('.doca-idioma').addEventListener('click', (event) => {
    const section = all('main section[id]').filter((item) => !item.hidden && item.getBoundingClientRect().top < innerHeight / 2).pop();
    event.currentTarget.hash = section ? section.id : '';
  });
  const invite = one('#convite');
  const portugueseBrowser = (navigator.language || 'pt').toLowerCase().startsWith('pt');
  invite.hidden = Boolean(saved) || portugueseBrowser !== english;
  one('button', invite).addEventListener('click', () => {
    save('music-time-idioma', english ? 'en' : 'pt');
    invite.hidden = true;
  });

  // Downloads dos instaladores desde a 5.0, contados pelo GitHub. Sem resposta, fica o número gravado na página
  const downloads = one('[data-downloads]');
  const savedTotal = Number(downloads.dataset.downloads);
  const written = (total) => total.toLocaleString(english ? 'en' : 'pt-BR');
  const countDownloads = async () => {
    try {
      const answer = await fetch('https://api.github.com/repos/eugilvando/Music-Time-Player/releases?per_page=100');
      if (!answer.ok) return savedTotal;
      const total = (await answer.json())
        .filter((release) => !release.draft && !release.prerelease && parseInt(release.tag_name.slice(1), 10) >= 5)
        .flatMap((release) => release.assets)
        .filter((file) => /\.(exe|deb|zip)$/.test(file.name))
        .reduce((sum, file) => sum + file.download_count, 0);
      return Math.max(total, savedTotal);
    } catch { return savedTotal; }
  };
  // Cada algarismo rola de 0 até o valor, e o disco gira junto, uma vez
  const drawDigits = (total) => {
    const digits = [...written(total)];
    const columns = digits.map((digit, index) => {
      if (!/\d/.test(digit)) return `<span class="contador-ponto">${digit}</span>`;
      const last = Math.min(index, 2) * 10 + Number(digit);
      return `<span data-ate="${last}">${Array.from({ length: last + 1 }, (_, n) => `<i>${n % 10}</i>`).join('')}</span>`;
    }).join('');
    downloads.innerHTML = `<span class="contador-lido">${written(total)}</span><span class="contador-rolo" aria-hidden="true">${columns}</span>`;
  };
  const rollTo = (total) => {
    drawDigits(total);
    const timing = { duration: 2200, easing: 'cubic-bezier(.16, 1, .3, 1)', fill: 'both' };
    all('[data-ate]', downloads).forEach((column, index) => {
      column.animate([{ transform: 'none' }, { transform: `translateY(-${column.dataset.ate}em)` }], { ...timing, delay: index * 120 });
    });
    one('.contador-disco').animate([{ rotate: '0deg' }, { rotate: '720deg' }], { ...timing, duration: 2800 });
  };
  let counting;
  new IntersectionObserver(([entry], observer) => {
    if (!entry.isIntersecting) return;
    observer.disconnect();
    counting = countDownloads();
    if (calm.matches) counting.then((total) => { downloads.textContent = written(total); });
  }, { rootMargin: '600px' }).observe(downloads);
  if (!calm.matches) {
    drawDigits(savedTotal);
    new IntersectionObserver(async ([entry], observer) => {
      if (!entry.isIntersecting) return;
      observer.disconnect();
      counting ??= countDownloads();
      const patience = new Promise((resolve) => { setTimeout(resolve, 1500, savedTotal); });
      rollTo(await Promise.race([counting, patience]));
    }, { threshold: 0.6 }).observe(one('.contador'));
  }

  function read(key) {
    try { return localStorage.getItem(key); } catch { return null; }
  }
  function save(key, value) {
    try { localStorage.setItem(key, value); } catch { /* sem armazenamento, a escolha vale só nesta página */ }
  }
})();
