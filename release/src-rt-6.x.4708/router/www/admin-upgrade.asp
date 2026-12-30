<!DOCTYPE html>
<!--
	Tomato GUI
	Copyright (C) 2006-2010 Jonathan Zarate
	http://www.polarcloud.com/tomato/

	For use with Tomato Firmware only.
	No part of this file may be used without permission.
-->
<html lang="en-GB">
<head>
<meta http-equiv="content-type" content="text/html;charset=utf-8">
<meta name="robots" content="noindex,nofollow">
<title>[<% ident(); %>] Admin: Upgrade</title>
<link rel="stylesheet" type="text/css" href="tomato.css">
<% css(); %>
<script src="tomato.js?r=@GIT_HASH@"></script>

<script>

//	<% nvram("jffs2_on,jffs2_auto_unmount,remote_upgrade"); %>

//	<% sysinfo(); %>

var t64 = null;
//	<% t64status(); %>

var cmdresult = '';
var xob = null;
var currentFilename = '';

function clock() {
	var t = ((new Date()).getTime() - startTime) / 1000;
	elem.setInnerHTML('afu-time', Math.floor(t / 60)+':'+Number(Math.floor(t % 60)).pad(2));
}

function displayFilename() {
	var afu_fname = E('afu-fname');

	currentFilename = cmdresult || '';
	if (currentFilename) {
		elem.setInnerHTML(afu_fname, escapeText(currentFilename));
		afu_fname.style.display = 'inline';
	}
	else
		afu_fname.style.display = 'none';

	cmdresult = '';
	updateFilenameDiff();
}

function fetchFilename() {
	if (xob)
		return;

	xob = new XmlHttp();
	xob.onCompleted = function(text, xml) {
		cmdresult = decodeText(text);
		displayFilename();
		xob = null;
	}
	xob.onError = function(x) {
		xob = null;
	}
	var c = 'ls -1 /rom/filename 2>/dev/null | head -n1';
	xob.post('shell.cgi', 'action=execute&command='+escapeCGI(c.replace(/\r/g, '')));
}

function triggerDownload(url) {
	var iframe = document.createElement('iframe');
	iframe.style.display = 'none';
	iframe.src = url;
	document.body.appendChild(iframe);
	setTimeout(function() { if (iframe.parentNode) iframe.parentNode.removeChild(iframe); }, 60000);
}

function downloadAllCritical() {
	var urls = [];
	var hid = '<% nv(http_id); %>';
	var mod = (t64 && t64.model) ? t64.model.toLowerCase() : 'router';
	var i, m;
	if (t64 && t64.mtds) {
		for (i = 0; i < t64.mtds.length; ++i) {
			m = t64.mtds[i];
			if (m[3])
				urls.push('/mtd_part/mtd'+m[0]+'-'+m[1]+'-'+mod+'.bin?_http_id='+hid);
		}
	}
	if (t64 && t64.bd)
		urls.push('/board_data/board_data-'+mod+'.bin?_http_id='+hid);
	urls.push('/nvram/nvram-'+mod+'.txt?_http_id='+hid);

	var idx = 0;
	var btn = E('t64-dl-all-btn');
	if (btn) btn.disabled = 1;
	function nextDl() {
		if (idx >= urls.length) {
			if (btn) btn.disabled = 0;
			return;
		}
		triggerDownload(urls[idx++]);
		setTimeout(nextDl, 1800);
	}
	nextDl();
}

function showT64() {
	var i, c, m, s, b;
	var hid = '<% nv(http_id); %>';

	if (!t64)
		t64 = { model: '', ok: 0, bd: 0, mtds: [], checks: [[0, 'The migration status could not be read']] };

	var mod = t64.model ? t64.model.toLowerCase() : 'router';
	var badge = t64.ok
		? '<span style="display:inline-block;padding:3px 8px;background:#e6f4ea;color:#137333;border:1px solid #137333;border-radius:3px;font-weight:bold">&#10004; Ready to install Tomato64<\/span>'
		: '<span style="display:inline-block;padding:3px 8px;background:#fce8e6;color:#c5221f;border:1px solid #c5221f;border-radius:3px;font-weight:bold">&#10008; Do NOT install Tomato64 yet<\/span>';

	s = '<div style="margin-bottom:10px">' + badge + (t64.model ? ' &nbsp;<b>Model:<\/b> ' + escapeHTML(t64.model) : '') + '<\/div>';
	s += '<div style="line-height:1.8">';
	for (i = 0; i < t64.checks.length; ++i) {
		c = t64.checks[i];
		s += (c[0]
			? '<span style="color:#137333;font-weight:bold">&#10004;<\/span> ' + escapeHTML(c[1])
			: '<span style="color:#c5221f;font-weight:bold">&#10008; ' + escapeHTML(c[1]) + ' - FAILED<\/span>') + '<br>';
	}
	s += '<\/div>';
	if (!t64.ok)
		s += '<div style="margin-top:8px;color:#c5221f"><b>Ask for help before proceeding. See /tmp/t64-migration.log for details.<\/b><\/div>';
	elem.setInnerHTML('afu-t64-status', s);

	b = '<div style="margin-bottom:10px">';
	b += '<input type="button" id="t64-dl-all-btn" value="Download All Critical Partitions" onclick="downloadAllCritical()"> ';
	b += '<small style="color:#555">(Streams each partition directly as raw .bin without using router RAM)<\/small>';
	b += '<\/div>';
	b += '<div style="line-height:2.0">';
	if (t64.bd) {
		b += '<div><b>board_data.bin<\/b> (Netgear factory calibration &amp; MACs) &mdash; ';
		b += '<a href="/board_data/board_data-'+mod+'.bin?_http_id='+hid+'">Download .bin<\/a><\/div>';
	}
	b += '<div><b>nvram.txt<\/b> (Full NVRAM variable dump) &mdash; ';
	b += '<a href="/nvram/nvram-'+mod+'.txt?_http_id='+hid+'">Download .txt<\/a><\/div>';
	if (t64.mtds && t64.mtds.length) {
		for (i = 0; i < t64.mtds.length; ++i) {
			m = t64.mtds[i];
			var tag = m[3] ? '<span style="color:#137333;font-weight:bold">[Critical]<\/span>' : '<span style="color:#666">[Data/Firmware]<\/span>';
			b += '<div><b>mtd' + m[0] + ' (' + escapeHTML(m[1]) + ')<\/b> &ndash; ' + scaleSize(m[2]) + ' ' + tag + ' &mdash; ';
			b += '<a href="/mtd_part/mtd'+m[0]+'-'+escapeHTML(m[1])+'-'+mod+'.bin?_http_id='+hid+'">Download .bin<\/a><\/div>';
		}
	}
	b += '<\/div>';
	elem.setInnerHTML('afu-t64-backups', b);
}

function updateFilenameDiff() {
	var selected = E('afu-selected-fname');
	var file = E('afu-file').value;
	var name = file ? file.replace(/^.*[\\\/]/, '') : '';

	if (!name) {
		selected.innerHTML = '';
		return;
	}

	if (!currentFilename) {
		selected.innerHTML = escapeText(name);
		return;
	}

	var a = name.toLowerCase();
	var b = currentFilename.toLowerCase();
	var html = '';
	var i;

	for (i = 0; i < name.length; i++) {
		var ch = name.charAt(i);
		if (i >= b.length || a.charAt(i) != b.charAt(i))
			html += '<span class="afu-diff">'+escapeText(ch)+'<\/span>';
		else
			html += escapeText(ch);
	}

	selected.innerHTML = html;
}

function upgrade() {
	var name;
	var i;
	var fom = document.form_upgrade;
	var ext;

	name = fixFile(fom.file.value);
	if (name.search(/\.(bin|trx|chk)$/i) == -1) {
		alert('Expecting a ".bin" or ".trx" file');
		return;
	}
	if (!confirm('Are you sure you want to upgrade using '+name+'?'))
		return;

	E('afu-upgrade-button').disabled = 1;

	elem.display('afu-input', 0);
	E('content').style.verticalAlign = 'middle';
	elem.display('afu-progress', 1);
	elem.display('navi', 0)
	elem.display('ident', 0)

	startTime = (new Date()).getTime();
	setInterval('clock()', 800);

	fom.action += '?_reset=0'; /* Tomato64 migration: nvram erase disabled */
	form.addIdAction(fom);

	fom.submit();
}

function earlyInit() {
	E('upgradenotice').style.display = (nvram.remote_upgrade == 1 ? 'none' : 'block');
	E('afu-size').innerHTML = scaleSize(sysinfo.totalfreeram)+'&nbsp; <small>(approx. file size that can be buffered in RAM)<\/small>';
/* JFFS2-BEGIN */
	if (nvram.jffs2_on != 0 && nvram.jffs2_auto_unmount == 0) {
		E('afu-warn').style.display = 'block';
		E('afu-input').style.display = 'none';
	}
/* JFFS2-END */
	showT64();
	insOvl();
	fetchFilename();
}
</script>
</head>

<body>
<table id="container">
<tr><td colspan="2" id="header">
	<div class="title"><a href="/">FreshTomato</a></div>
	<div class="version">Version <% version(); %> on <% nv("t_model_name"); %><span class="blinking bl2"><script><% anonupdate(); %> anon_update()</script>&nbsp;</span></div>
</td></tr>
<tr id="body"><td id="navi"><script>navi()</script></td>
<td id="content">
<div id="ident"><% ident(); %> | <script>wikiLink();</script></div>

<!-- / / / -->

<div id="afu-input">
	<div class="section-title">1. Tomato64 Migration Readiness</div>
	<div class="section">
		<div id="afu-t64-status" style="padding:6px 4px"></div>
	</div>

	<br>

	<div class="section-title">2. Pre-Flash Partition &amp; NVRAM Backups</div>
	<div class="section">
		<div id="afu-t64-backups" style="padding:6px 4px"></div>
	</div>

	<br>

	<div class="section-title">3. Upgrade Firmware</div>
	<div class="section">
<!--USBAP-BEGIN -->
		<div class="fields"><div class="about"><b>WARNING! This router (with wl_high module) requires Wi-Fi to be turned off for the upgrade to work properly, so only update it using a cable connection!</b></div></div>
<!--USBAP-END -->
		<div class="fields" id="upgradenotice" style="display:none"><div class="about"><b>Note: Remote upgrade is disabled. You can enable it (not recommended) <a href="admin-access.asp">here</a>.</b></div></div>
		<div>
			<form name="form_upgrade" method="post" action="upgrade.cgi" enctype="multipart/form-data">
				<script>
				createFieldTable('', [ { title: 'Current Version:',text: '<% version(1); %>' },
				                       { title: 'Free RAM:',text: '<span id="afu-size"></span>' },
				                       null,
				                       { title: 'Erase NVRAM',text: '<b>Disabled in the Tomato64 migration build.<\/b> <small>Tomato64 relies on the board ID, MACs and radio calibration in NVRAM; only this FreshTomato build can rebuild them after an erase.<\/small>' },
				                       null,
				                       { title: '&nbsp;',text: 'Select a <a href="https://freshtomato.org/downloads/"> valid firmware<\/a> to install (.trx or .bin):' },
				                       { title: 'Current File:',text: '<span id="afu-fname" class="disabled"><\/span>' },
				                       { title: 'Upgrade File:',text: '<div id="afu-selected-fname"><\/div>'+filePicker('afu-file', 'file', '', 'updateFilenameDiff()') },
				                       { title: '&nbsp;',text: '<input type="button" id="afu-upgrade-button" value="🛠️ Upgrade" onclick="upgrade()">' }
				]);
				</script>
			</form>
		</div>
	</div>
</div>

<!-- / / / -->

<!--JFFS2-BEGIN -->
<div class="note-warning" id="afu-warn">
	<b>Upgrading firmware with JFFS enabled is not possible. You might now:</b><br><br>
	- <a href="admin-jffs2.asp">Manually unmount the JFFS partition</a> first before re-attempting the upgrade<br><br>
	- <a href="admin-access.asp">Enable the Unmount JFFS during upgrade</a> option<br><br>
	In either cases make sure you have a backup of the content as, due to the operation performed, it is not guaranteed the content of JFFS will be preserved.
</div>
<!--JFFS2-END -->

<!-- / / / -->

<div id="afu-progress" style="display:none;margin:auto">
	<img src="spin.svg" alt="" style="vertical-align:baseline"> &nbsp;<span id="afu-time">0:00</span><br>
	Please wait while the firmware is uploaded &amp; flashed.<br>
	<b>Warning:</b> Do not interrupt this browser or the router!<br>
</div>

<!-- / / / -->

<div id="footer">
	&nbsp;
</div>

</td></tr>
</table>
<script>earlyInit();</script>
</body>
</html>
