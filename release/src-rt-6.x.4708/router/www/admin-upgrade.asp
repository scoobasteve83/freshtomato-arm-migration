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
<script src="tomato.js"></script>

<script>

//	<% nvram("jffs2_on,jffs2_auto_unmount,remote_upgrade"); %>

//	<% sysinfo(); %>

var cmdresult = '';
var xob = null;

function downloadBoardData() {
	var st = E('afu-bd-status');
	if (st) st.innerHTML = '<b>board_data.bin download started.</b> Keep this backup file safe.';
}
function probeBdNvram() {
	var res = E('afu-bd-rec-res'); res.innerHTML = 'Reading NVRAM...';
	var req = new XmlHttp();
	req.onCompleted = function(t) {
		if (t && t.indexOf('PROBE|') === 0) {
			var a = t.substring(6).split('|'), f = [];
			if (a[0]) { E('afu-bd-mac').value = a[0]; f.push('MAC'); }
			if (a[1]) { E('afu-bd-ser').value = a[1]; f.push('Serial'); }
			if (a[2]) { E('afu-bd-pin').value = a[2]; f.push('WPS PIN'); }
			if (a[3]) { E('afu-bd-cal').value = a[3]; f.push('Cal'); }
			res.innerHTML = f.length ? '<b style="color:green">Populated from NVRAM (' + f.join(', ') + '). Verify MAC/Serial/PIN against your router sticker.</b>' : '<b>Enter LAN MAC from router sticker (Serial/PIN auto-generate if blank).</b>';
		} else res.innerHTML = '<b style="color:red">NVRAM read failed.</b>';
	};
	req.onError = function() { res.innerHTML = '<b style="color:red">Request error.</b>'; };
	req.post('recover_board_data.cgi', '_http_id=<% nv(http_id); %>');
}
function buildDownloadBd() {
	var mac = E('afu-bd-mac').value.replace(/^\s+|\s+$/g, '');
	var ser = E('afu-bd-ser').value.replace(/^\s+|\s+$/g, '');
	var pin = E('afu-bd-pin').value.replace(/^\s+|\s+$/g, '');
	var cal = E('afu-bd-cal').value.replace(/^\s+|\s+$/g, '');
	if (!/^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/.test(mac)) { alert('Enter a valid LAN MAC address (XX:XX:XX:XX:XX:XX).'); return; }
	window.location.href = '/rebuilt-board_data.bin?_http_id=<% nv(http_id); %>&mac=' + encodeURIComponent(mac) + '&serial=' + encodeURIComponent(ser) + '&wps_pin=' + encodeURIComponent(pin) + '&cal=' + encodeURIComponent(cal);
}
function toggleBdRecover() {
	var open = E('afu-bd-rec-chk').checked;
	E('afu-bd-rec-box').style.display = open ? 'block' : 'none';
	if (open) probeBdNvram();
}
function checkBoardData() {
	var req = new XmlHttp();
	req.onCompleted = function(text) {
		if (text && text.replace(/\s+/g, '') == '1') { var r = E('afu-bd-row'); if (r) r.style.display = 'block'; }
	};
	req.onError = function() { var r = E('afu-bd-row'); if (r) r.style.display = 'block'; };
	req.post('board_data/board_data.bin', 'check=1&_http_id=<% nv(http_id); %>');
}
function clock() {
	var t = ((new Date()).getTime() - startTime) / 1000;
	elem.setInnerHTML('afu-time', Math.floor(t / 60)+':'+Number(Math.floor(t % 60)).pad(2));
}

function displayFilename() {
	var afu_fname = E('afu-fname');

	if (cmdresult) {
		elem.setInnerHTML(afu_fname, '&nbsp; '+escapeText(cmdresult));
		afu_fname.style.display = 'block';
	}
	else
		afu_fname.style.display = 'none';

	cmdresult = '';
}

function fetchFilename() {
	if (xob)
		return;

	xob = new XmlHttp();
	xob.onCompleted = function(text, xml) {
		eval(text);
		displayFilename();
		xob = null;
	}
	xob.onError = function(x) {
		xob = null;
	}
	var c = 'ls -1 /rom/filename 2>/dev/null | head -n1';
	xob.post('shell.cgi', 'action=execute&command='+escapeCGI(c.replace(/\r/g, '')));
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
	E('afu-size').innerHTML = '&nbsp; '+scaleSize(sysinfo.totalfreeram)+'&nbsp; <small>(approx. size that can be buffered completely in RAM)<\/small>';
/* JFFS2-BEGIN */
	if (nvram.jffs2_on != 0 && nvram.jffs2_auto_unmount == 0) {
		E('afu-warn').style.display = 'block';
		E('afu-input').style.display = 'none';
	}
/* JFFS2-END */
	insOvl();
	fetchFilename();
	checkBoardData();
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
	<div class="section-title">Upgrade Firmware</div>
	<div class="section">
<!--USBAP-BEGIN -->
		<div class="fields"><div class="about"><b>WARNING! This router (with wl_high module) requires Wi-Fi to be turned off for the upgrade to work properly, so only update it using a cable connection!</b></div></div>
<!--USBAP-END -->
		<div class="fields" id="upgradenotice" style="display:none"><div class="about"><b>Note: Remote upgrade is disabled. You can enable it (not recommended) <a href="admin-access.asp">here</a>.</b></div></div>
		<div>
			<form name="form_reset" action="javascript:{}">
				<div class="afu-form">
					<b>Tomato64 migration build:</b> erasing NVRAM together with an upgrade is disabled. Tomato64 relies on the board ID, MACs and radio calibration in NVRAM; only this FreshTomato build can rebuild them after an erase. Back up your board_data before installing Tomato64 (see the install guide).
				</div>
			</form>
			<div class="afu-form">Select a valid <a href="https://freshtomato.org/downloads/">firmware</a> to install (.trx or .bin):</div>
			<form name="form_upgrade" method="post" action="upgrade.cgi" enctype="multipart/form-data">
				<div class="afu-form">
					<input type="file" name="file" class="upgrade-file">
					<p>
					<input type="button" id="afu-upgrade-button" value="Upgrade" onclick="upgrade()">
				</div>
			</form>
			<div id="afu-bd-row" class="afu-form" style="display:none;margin-top:10px;padding-top:10px;border-top:1px solid #ccc">
				<div><a href="/board_data/board_data.bin?_http_id=<% nv(http_id); %>" download="board_data.bin" onclick="downloadBoardData()"><b>&raquo; Download board_data.bin</b></a> &nbsp;<span id="afu-bd-status"><small>Recommended: download a backup of your factory board_data before migrating.</small></span></div>
				<div style="margin-top:8px"><label><input type="checkbox" id="afu-bd-rec-chk" onclick="toggleBdRecover()"> <b>Build Rebuilt board_data.bin from NVRAM</b></label></div>
				<div id="afu-bd-rec-box" style="display:none;margin-top:6px;padding:8px;border:1px solid #ccc">
					<div><input type="button" value="Scan NVRAM" onclick="probeBdNvram()"> &nbsp;<span id="afu-bd-rec-res"></span></div>
					<div style="margin-top:6px">LAN MAC (required): <input type="text" id="afu-bd-mac" size="20" placeholder="XX:XX:XX:XX:XX:XX"></div>
					<div style="margin-top:4px">Serial Number (optional): <input type="text" id="afu-bd-ser" size="18" placeholder="Auto if blank"></div>
					<div style="margin-top:4px">8-Digit WPS PIN (optional, WPS stays disabled): <input type="text" id="afu-bd-pin" size="12" placeholder="Auto if blank"></div>
					<div style="margin-top:4px">Wi-Fi Calibration (<code>rpcal</code>): <input type="text" id="afu-bd-cal" size="56"></div>
					<div style="margin-top:6px"><input type="button" value="Build &amp; Download rebuilt-board_data.bin" onclick="buildDownloadBd()"></div>
					<div style="margin-top:8px;padding-top:6px;border-top:1px dashed #ccc"><small><b>How to upload once booted into FreshTomato:</b><br>1. Copy <code>rebuilt-board_data.bin</code> to <code>/tmp/bd.bin</code> on the router (e.g. <code>scp -O rebuilt-board_data.bin root@192.168.1.1:/tmp/bd.bin</code>).<br>2. SSH into the router and write it to flash: <code>mtd-write2 /tmp/bd.bin board_data &amp;&amp; reboot</code></small></div>
				</div>
			</div>
			<table class="afu-info-table"><tr>
				<td>Current Version:</td>
				<td>&nbsp; <% version(1); %></td>
			</tr>

			<tr>
				<td>Current Filename:</td>
				<td id="afu-fname"></td>
			</tr>


			<tr>
				<td>Free Memory:</td>
				<td id="afu-size"></td>
			</tr></table>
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
