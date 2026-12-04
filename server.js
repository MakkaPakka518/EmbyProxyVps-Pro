#!/usr/bin/env node
'use strict';
// EmbyProxy VPS Pro v2.3.1 — 薄入口：加载固定 Node 22.23.2 编译的字节码核心
require('bytenode');
require('./server.jsc');
