# Redirect-only service for talivo.org / www.talivo.org / admin.talivo.org.
# Canonical pages live on learnfromdata.ai (deploy/learnfromdata-site).

FROM --platform=linux/amd64 nginx:alpine
COPY deploy/railway-web/nginx.conf /etc/nginx/conf.d/default.conf
COPY deploy/railway-web/start.sh /start.sh
RUN chmod +x /start.sh

EXPOSE 80
CMD ["/start.sh"]
