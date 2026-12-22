ARG BUILD_FROM=ghcr.io/zaintechsavvy/hearth:0.2.20
FROM ${BUILD_FROM}
USER root
COPY run.sh /run.sh
RUN chmod 755 /run.sh
CMD ["/run.sh"]
