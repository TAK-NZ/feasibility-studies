. /dev/shm/ocsp-spike/lib.sh
aws s3 cp s3://$S3_TAK_CONFIG_BUCKET/spike-ocsp/ocsp-responder.gz /tmp/ocsp-responder.gz --only-show-errors && gunzip -f /tmp/ocsp-responder.gz && chmod +x /tmp/ocsp-responder && ls -la /tmp/ocsp-responder
/tmp/ocsp-responder -h 2>&1 | head -8
