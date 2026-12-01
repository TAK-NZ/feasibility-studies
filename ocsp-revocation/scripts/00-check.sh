. /dev/shm/ocsp-spike/lib.sh
cat -A $D/index.txt | cut -c1-200; echo; cat -A $D/index.txt.attr
ss -ltn | grep -E ':(8089|8443|2560) '; ps -eo pid,etime,args | grep -c "[t]akserver.war"
tail -5 $D/tak-restart.log 2>/dev/null | cut -c1-200
