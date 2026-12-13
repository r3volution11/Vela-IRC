---
title: Join a Channel With Vela
titleTemplate: false
description: Channel links open an IRC channel in Vela on Mac, iPhone and iPad. Without Vela, this page shows the server, port and channel to join from any IRC client.
sidebar: false
aside: false
outline: false
editLink: false
lastUpdated: false
prev: false
next: false
head:
  - - meta
    - property: og:title
      content: Join a Channel With Vela
  - - meta
    - name: twitter:title
      content: Join a Channel With Vela
  # Other sites only ever learn this page's origin, never its link.
  - - meta
    - name: referrer
      content: strict-origin-when-cross-origin
---

<!--
  The page channel links open: https://velairc.app/join/?server=irc.libera.chat&channel=%23vela
  With Vela installed, the link opens Vela instead (public/.well-known/apple-app-site-association).
  Pre-launch copy on main: the interactive part (JoinChannel.vue) arrives with Vela 2.0's site.
-->

## What's a Channel Link? {#about}

A channel link opens an IRC channel in Vela, on Mac, iPhone and iPad. With Vela installed, the link opens Vela, ready to join. Without it, the link opens this page. To join from any other IRC client, connect with TLS to the link's `server`, on port 6697 unless it names another, and join its `channel`.

A channel link names a server and a channel:

```text
https://velairc.app/join/?server=irc.libera.chat&channel=%23vela
```

- **`server`** is the server's address, a name such as `irc.libera.chat` or an IPv4 address. Add `:port` when the port isn't 6697. Vela always connects with TLS.
- **`channel`** is the channel's name, with its `#` written as `%23`. A name without `#`, `&`, `+` or `!` in front gets a `#`.

A link never names its network. Vela names the network from the server's address, for the networks Vela knows, and show the address itself for any other, so a link can't pass itself off as a network it isn't. See [Joining Channels](/guide/joining-channels) for joining in Vela.

This page sends nothing anywhere. See [Privacy](/help/privacy#channel-links).
