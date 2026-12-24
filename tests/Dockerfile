ARG IMAGE
FROM ${IMAGE}
RUN apt-get update \
  && apt-get install --yes --no-install-recommends iproute2 python3-venv sudo \
  && python3 -m venv /opt/ansible
COPY requirements.txt /tmp/requirements.txt
RUN /opt/ansible/bin/pip install --requirement /tmp/requirements.txt
ENV PATH=/opt/ansible/bin:$PATH
CMD ["/role/tests/apply.sh"]
