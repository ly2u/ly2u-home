const clock = document.querySelector('#clock');
const year = document.querySelector('#year');

const formatShanghaiTime = new Intl.DateTimeFormat('zh-CN', {
  timeZone: 'Asia/Shanghai',
  hour: '2-digit',
  minute: '2-digit',
  second: '2-digit',
  hour12: false,
});

function updateClock() {
  if (clock) clock.textContent = formatShanghaiTime.format(new Date());
}

if (year) year.textContent = new Date().getFullYear();
updateClock();
setInterval(updateClock, 1000);
