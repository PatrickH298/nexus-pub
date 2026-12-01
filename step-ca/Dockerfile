# /home/admin/compose/step-ca/Dockerfile
FROM smallstep/step-ca:0.30.2
USER root
RUN cp /usr/local/bin/step-ca /tmp/s && mv -f /tmp/s /usr/local/bin/step-ca \
 && chmod 0755 /usr/local/bin/step-ca
USER step
