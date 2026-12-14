/** The Hearth mark, a rounded house outline traced from the app icon on a 1024 by 1024 grid. Fill it even-odd. */
export const MARK = {
  path: "M240 907H784Q904 907 904 787V460Q904 415 869 385L618 163C576 127 546 122 512 122C478 122 448 127 406 163L155 385Q120 415 120 460V787Q120 907 240 907ZM285 808H740Q808 808 808 740V505Q808 470 778 440L590 268Q512 200 435 268L245 440Q215 470 215 505V740Q215 808 285 808Z",
  /** The square just around the house, for drawing the mark on its own. */
  bounds: "116 118 792 792",
} as const;
