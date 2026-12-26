const $ = (id) => document.getElementById(id);
function row(title, actions) {
  const li = document.createElement('li');
  const span = document.createElement('span');
  span.textContent = title;          // titles come from YouTube: never treat them as HTML
  li.append(span, ...actions.map(([label, run]) => {
    const button = document.createElement('button');
    button.textContent = label;
    button.onclick = run;
    return button;
  }));
  return li;
}
let finished = 0;
function showJobs(jobs) {
  $('jobs').replaceChildren(...jobs.map((job) => {
    const cancel = ['取消', () => copytube.call('cancel', job.key)];
    const actions = ['running', 'waiting'].includes(job.state) ? [cancel]
      : job.state === 'failed' ? [['重試', () => copytube.call('retry', job.key)], ['移除', cancel[1]]] : [['移除', cancel[1]]];
    const item = row(`${job.title}　${job.status}`, actions);
    const percent = parseFloat(job.status);
    if (job.state === 'running' && !Number.isNaN(percent)) {
      const bar = document.createElement('progress');
      bar.max = 100;
      bar.value = percent;
      item.querySelector('span').after(bar);
    }
    return item;
  }));
  // Only when another download has finished: rebuilding the list on every progress line swallows clicks.
  const done = jobs.filter((job) => job.state === 'done').length;
  if (done > finished) refresh();
  finished = done;
}
async function refresh() {
  const { files, favorites } = await copytube.call('library');
  $('files').replaceChildren(...files.map((name) => row(name, [
    ['播放', () => copytube.call('play', name)],
    ['刪除', async () => { if (confirm(`把「${name}」移到資源回收筒？`)) { await copytube.call('trash', name); refresh(); } }]])));
  $('favorites').replaceChildren(...favorites.map((item) => row(item.title, [
    ['觀看', () => copytube.call('watch', item.url)],
    ['移除', async () => { await copytube.call('unfavorite', item.url); refresh(); }]])));
}
document.querySelector('[data-go]').onclick = () => copytube.call('youtube');
$('open').onclick = () => copytube.call('choose');
$('folder').onclick = () => copytube.call('folder');
copytube.onJobs(showJobs);
copytube.call('jobs').then(showJobs);
refresh();
