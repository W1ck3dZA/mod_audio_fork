# Smoke test: mod_audio_fork in the FreeSWITCH it was built for, with a real SIP call and a websocket server.
# From the repo root, after docker/build.Dockerfile:
#   docker build -f test/smoke/Dockerfile -t mod-audio-fork-smoke .
#   docker run --rm --network <any bridge network> mod-audio-fork-smoke
# (It needs a non-loopback address for the SIP self-call, so not --network none.)
FROM mod-audio-fork-build
ENV FS=/usr/local/freeswitch/etc/freeswitch
RUN cp build/mod_audio_fork.so /usr/local/freeswitch/lib/freeswitch/mod/ \
    && sed -i 's|<load module="mod_sndfile"/>|<load module="mod_sndfile"/>\n    <load module="mod_audio_fork"/>|' $FS/autoload_configs/modules.conf.xml \
    && grep -q mod_audio_fork $FS/autoload_configs/modules.conf.xml \
    && sed -i 's|name="listen-ip" value="::"|name="listen-ip" value="127.0.0.1"|' $FS/autoload_configs/event_socket.conf.xml \
    && sed -i 's|global_codec_prefs=[^"]*|global_codec_prefs=PCMU,PCMA|; s|outbound_codec_prefs=[^"]*|outbound_codec_prefs=PCMU,PCMA|' $FS/vars.xml
COPY test/smoke /src/test/smoke
COPY test/smoke/fork_test.xml $FS/dialplan/public/00_fork_test.xml
CMD ["sh", "/src/test/smoke/run.sh"]
