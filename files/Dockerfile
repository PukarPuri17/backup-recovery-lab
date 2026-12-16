FROM alpine:3.22
RUN apk add --no-cache samba && adduser -D -H -s /sbin/nologin staff
COPY smb.conf /etc/samba/smb.conf
CMD ["sh", "-c", "chown staff /srv/office && printf '%s\\n%s\\n' \"$SMB_PASSWORD\" \"$SMB_PASSWORD\" | smbpasswd -s -a staff && exec smbd --foreground --no-process-group --debug-stdout"]
