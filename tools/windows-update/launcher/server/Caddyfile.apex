moterrain.ru, apex.138-124-99-171.sslip.io {
	root * /srv/apex
	header {
		X-Content-Type-Options nosniff
		Referrer-Policy no-referrer
		Content-Security-Policy "default-src 'none'; img-src 'self'; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'"
	}
	@asset path_regexp game ^/windows/[a-f0-9]{64}/APEXGrandPrix\.(exe|blocks|delta)$
	handle @asset {
		header Cache-Control "public, max-age=86400, immutable"
		file_server
	}
    handle /windows/r2.json {
        header Cache-Control "no-store"
        rewrite * /r2/r2.json
        file_server
    }
    handle /MOTERRAIN-Launcher.exe {
        header Cache-Control "no-cache, must-revalidate"
        header Content-Disposition "attachment; filename=MOTERRAIN-Launcher.exe"
        rewrite * /APEX-Launcher.exe
        file_server
    }
    @public path /MOTERRAIN-Launcher.exe.sha256 / /index.html /apex.png /aurora.webp /APEX-Launcher.exe /APEX-Launcher.exe.sha256 /windows/channel.json /launcher.json
	handle @public {
		header Cache-Control "no-cache, must-revalidate"
		header /APEX-Launcher.exe Content-Disposition "attachment; filename=APEX-Launcher.exe"
		file_server
	}
	respond 404
}

www.moterrain.ru {
    redir https://moterrain.ru{uri} 308
}
