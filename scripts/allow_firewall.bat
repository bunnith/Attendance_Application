@echo off
echo Adding firewall rule for Laravel development server (port 8000)...
netsh advfirewall firewall add rule name="Laravel Dev Server" dir=in action=allow protocol=TCP localport=8000
echo.
echo Firewall rule added successfully!
echo Your phone should now be able to reach the Laravel server.
echo.
pause
