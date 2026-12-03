_final: prev: {
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (pyFinal: pyPrev: {
      # mitmproxy 12.3.1 requires aioquic before 1.3.
      mitmproxy = pyPrev.mitmproxy.override { aioquic = pyFinal.aioquic_1_2; };
    })
  ];
}
