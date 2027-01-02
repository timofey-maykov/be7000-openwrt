// BEGIN beam-home presentation
  let req = this.env.http;
  let target = req.getenv('PATH_INFO') || '/';
  let home = target == '/admin/status/beam-home' || target == '/admin/status/beam-home/';
  let first = (target == '/' || target == '/admin/status/overview' || target == '/admin/status/overview/') &&
    !req.getenv('QUERY_STRING') && req.getenv('REQUEST_METHOD') == 'GET' &&
    access('/etc/beam-home.first') && !access('/etc/beam-home.done');
  let login = path == 'sysauth' || match(path, /^themes\/[^\/]+\/sysauth$/);
  let landing = login || (this.env.ctx.authuser == 'root' &&
    (path == 'view' || path == 'admin_status/index'));
  // Never redirect deep links, form submissions, the setup wizard or API requests.
  if (!first && (target == '/' || target == '/admin' || target == '/admin/') &&
      req.getenv('REQUEST_METHOD') == 'GET' && !req.getenv('QUERY_STRING') &&
      landing) {
    let start = this.env.config.main.beam_start;
    if (!start && require('fs').readfile('/etc/beam-home.done') == 'home')
      start = 'home';
    let dest = start == 'home' ? 'admin/status/beam-home' :
               start == 'vantage' ? 'admin/dashboard' : 'admin/status/overview';
    let page = this.env.dispatcher.lookup(dest);
    if ((start == 'vantage' && (page?.node?.action?.path != 'vantage/overview' ||
         !access('/www/luci-static/resources/view/vantage/overview.js'))) ||
        (start == 'home' && !access('/www/luci-static/resources/view/beam-home.js')))
      page = this.env.dispatcher.lookup('admin/status/overview');
    if (page?.node?.satisfied && page.node != this.env.dispatched)
      return req.redirect(page.url);
  }
  if (((home && (login || path == 'view')) || (first && landing)) && this.is_ucode_template('beam-home-shell')) {
    if (first && (login || this.env.ctx.authuser == 'root'))
      return req.redirect(this.env.dispatcher.build_url('admin','status','beam-home'));
    if (home && (login || scope?.view == 'beam-home')) {
      let rt = this;
      try {
        let welcome = login && req.getenv('REQUEST_METHOD') == 'GET' &&
          access('/etc/beam-home.first') && !access('/etc/beam-home.done') &&
          !scope.fuser && !scope.auth_plugin && !scope.auth_fields && !scope.auth_html &&
          !scope.auth_assets && !scope.auth_message &&
          !!match(require('fs').readfile('/etc/shadow') ?? '', /(^|\n)root::/);
        let content = render(() => rt.render_any('beam-home-shell', { login, welcome,
          original: () => rt.render_any('view', scope),
          form: () => rt.render_any('sysauth', { ...scope, include: () => {} }) }));
        req.header('Cache-Control','no-store');
        return req.write(content);
      } catch (e) { warn('Beam Home presentation unavailable\n'); }
    }
  }
// END beam-home presentation
