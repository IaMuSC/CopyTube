const value = (id) => Number(document.getElementById(id).value);
document.getElementById('start').onclick = async () => {
  await copytube.call('download', { height: value('height'), audioKbps: value('audio'), channels: value('channels') });
  window.close();
};
