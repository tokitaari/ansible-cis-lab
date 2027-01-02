# Ansible control node
ARG BASE_IMAGE=python:3.13-slim-trixie
FROM ${BASE_IMAGE}
ENV PIP_NO_CACHE_DIR=1 PIP_DISABLE_PIP_VERSION_CHECK=1 PYTHONDONTWRITEBYTECODE=1
# UTF-8 locale: without it 'less' treats the exercise texts (★, ä, ö) as binary
ENV LANG=C.UTF-8 LC_ALL=C.UTF-8 LESSCHARSET=utf-8 PAGER="less -FRX" LESS="-FRX" \
    LESSOPEN="|/usr/local/bin/lab-lesspipe %s" EDITOR=vim VISUAL=vim TERM=xterm-256color
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      openssh-client git less nano vim jq procps iputils-ping bash-completion tzdata \
 && rm -rf /var/lib/apt/lists/*
# Pinned versions, shared with CI - see requirements.txt
COPY requirements.txt /tmp/requirements.txt
RUN pip install -r /tmp/requirements.txt && rm /tmp/requirements.txt
# OpenSCAP (L21, 6.04) and the ComplianceAsCode content (L22, 6.05): the scanner tools, the build
# tools, the sources at one pinned commit, and the two data streams that no distribution package
# of a lab target delivers. The commit is from the development branch after 0.1.83: that release
# has no CIS profile for Ubuntu 26.04. Source and data streams are read-only for the learner.
ARG CAC_REF=d03edcc05eb4fb81034d358a657045283486d40d
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      openscap-scanner openscap-utils cmake ninja-build xsltproc libxml2-utils \
 && rm -rf /var/lib/apt/lists/* \
 && git init -q /opt/cac/content \
 && git -C /opt/cac/content fetch -q --depth 1 https://github.com/ComplianceAsCode/content.git "${CAC_REF}" \
 && git -C /opt/cac/content -c advice.detachedHead=false checkout -q FETCH_HEAD \
 && rm -rf /opt/cac/content/.git \
 && cmake -S /opt/cac/content -B /tmp/cac -G Ninja -DPython_EXECUTABLE=/usr/local/bin/python3 \
      -DSSG_PRODUCT_DEFAULT=OFF -DSSG_PRODUCT_DEBIAN13=ON -DSSG_PRODUCT_UBUNTU2604=ON \
 && ninja -C /tmp/cac debian13-content ubuntu2604-content \
 && install -D -m 0644 -t /opt/cac/ds /tmp/cac/ssg-debian13-ds.xml /tmp/cac/ssg-ubuntu2604-ds.xml \
 && printf '%s\n' "${CAC_REF}" > /opt/cac/REVISION \
 && rm -rf /tmp/cac
# oh-my-bash, system-wide (read-only); per-user cache goes to ~/.local/state
ARG OMB_REF=master
RUN git clone --depth 1 --branch "${OMB_REF}" https://github.com/ohmybash/oh-my-bash.git /opt/oh-my-bash \
 && rm -rf /opt/oh-my-bash/.git
# Baked copies (fallback) - the live versions come from the mounted repo /lab/control/
COPY lab lab-view lab-lesspipe skel-bashrc bashrc.sh vimrc.local /usr/local/lib/lab/
COPY live-wrapper /usr/local/lib/lab/live-wrapper
COPY entrypoint.sh /usr/local/bin/lab-entrypoint
RUN chmod 0755 /usr/local/lib/lab/* /usr/local/bin/lab-entrypoint \
 && for t in lab lab-view lab-lesspipe; do ln -sf /usr/local/lib/lab/live-wrapper "/usr/local/bin/$t"; done \
 && printf '%s\n' '# lab: load the current shell config from the repository' \
      'if [ -r /lab/control/skel-bashrc ]; then . /lab/control/skel-bashrc; else . /usr/local/lib/lab/skel-bashrc; fi' \
      > /etc/skel/.bashrc \
 && printf '\n%s\n' 'if [ -r /lab/control/bashrc.sh ]; then . /lab/control/bashrc.sh; else . /usr/local/lib/lab/bashrc.sh; fi' \
      >> /etc/bash.bashrc \
 && printf '%s\n' '" lab: load the current vim config from the repository' \
      'if filereadable("/lab/control/vimrc.local") | source /lab/control/vimrc.local | else | source /usr/local/lib/lab/vimrc.local | endif' \
      > /etc/vim/vimrc.local
WORKDIR /lab
ENTRYPOINT ["/usr/local/bin/lab-entrypoint"]
CMD ["sleep", "infinity"]
