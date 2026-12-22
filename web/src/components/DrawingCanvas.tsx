import {
  useEffect,
  useRef,
  useState,
  type MouseEvent as ReactMouseEvent,
  type PointerEvent as ReactPointerEvent,
} from 'react';
import {
  MAX_STROKE_POINTS,
  STROKE_DECIMALS,
  type DrawStroke,
} from '../../../shared/protocol';

export interface PendingStroke {
  playerId: string;
  points: Array<[number, number]>;
}

interface DrawingCanvasProps {
  strokes?: readonly DrawStroke[];
  pending?: PendingStroke | null;
  order?: readonly string[];
  players?: readonly { id: string }[];
  canDraw?: boolean;
  activePlayerId?: string | null;
  onStrokeComplete?: (points: Array<[number, number]>) => void;
  className?: string;
}

const STROKE_COLORS = [
  'var(--accent)',
  'var(--aurora-0)',
  'var(--aurora-2)',
  'var(--aurora-3)',
] as const;

export function strokeColorFor(
  playerId: string,
  order: readonly string[] | undefined,
  players: readonly { id: string }[] | undefined,
): string {
  let index = order?.indexOf(playerId) ?? -1;
  if (index < 0) {
    index = players?.findIndex((player) => player.id === playerId) ?? -1;
  }
  if (index < 0) index = 0;
  return STROKE_COLORS[index % STROKE_COLORS.length]!;
}

const STROKE_SCALE = 10 ** STROKE_DECIMALS;

function roundCoordinate(value: number): number {
  return Math.round(value * STROKE_SCALE) / STROKE_SCALE;
}

/** Samples a long stroke evenly, keeping its first and last points (F1). */
function downsample(points: Array<[number, number]>): Array<[number, number]> {
  if (points.length <= MAX_STROKE_POINTS) return points;
  const step = (points.length - 1) / (MAX_STROKE_POINTS - 1);
  return Array.from(
    { length: MAX_STROKE_POINTS },
    (_, index) => points[Math.round(index * step)]!,
  );
}

function clamp01(value: number): number {
  if (!Number.isFinite(value)) return 0;
  return Math.min(1, Math.max(0, value));
}

interface RenderedStroke {
  key: string;
  playerId: string;
  points: Array<[number, number]>;
  pending: boolean;
}

function StrokeShape({
  stroke,
  color,
  className,
}: {
  stroke: RenderedStroke;
  color: string;
  className?: string;
}) {
  const classes =
    `draw-stroke${stroke.pending ? ' pending' : ''}${className ? ` ${className}` : ''}`;
  if (stroke.points.length === 1) {
    const [x, y] = stroke.points[0]!;
    return (
      <circle
        className={classes}
        data-player-id={stroke.playerId}
        data-pending={stroke.pending ? 'true' : undefined}
        cx={x}
        cy={y}
        r={0.012}
        fill={color}
        stroke="none"
      />
    );
  }
  const points = stroke.points.map(([x, y]) => `${x},${y}`).join(' ');
  return (
    <polyline
      className={classes}
      data-player-id={stroke.playerId}
      data-pending={stroke.pending ? 'true' : undefined}
      points={points}
      fill="none"
      stroke={color}
      strokeWidth={6}
      strokeLinecap="round"
      strokeLinejoin="round"
      vectorEffect="non-scaling-stroke"
    />
  );
}

export function DrawingCanvas({
  strokes = [],
  pending = null,
  order,
  players,
  canDraw = false,
  activePlayerId = null,
  onStrokeComplete,
  className,
}: DrawingCanvasProps) {
  type CanvasEvent =
    | ReactPointerEvent<SVGSVGElement>
    | ReactMouseEvent<SVGSVGElement>;
  const [livePoints, setLivePoints] = useState<Array<[number, number]>>([]);
  const [dragging, setDragging] = useState(false);
  const activePointerRef = useRef<number | null>(null);
  const sourceRef = useRef<'pointer' | 'mouse' | null>(null);
  const liveRef = useRef<Array<[number, number]>>([]);

  useEffect(() => {
    if (canDraw) return;
    activePointerRef.current = null;
    sourceRef.current = null;
    liveRef.current = [];
    setLivePoints([]);
    setDragging(false);
  }, [canDraw]);

  const pointFromEvent = (event: CanvasEvent): [number, number] => {
    const rect = event.currentTarget.getBoundingClientRect();
    const width = rect.width || event.currentTarget.clientWidth || 1;
    const height = rect.height || event.currentTarget.clientHeight || 1;
    const x = clamp01((event.clientX - rect.left) / width);
    const y = clamp01((event.clientY - rect.top) / height);
    return [roundCoordinate(x), roundCoordinate(y)];
  };

  const pointerIdOf = (event: ReactPointerEvent<SVGSVGElement>): number =>
    event.pointerId ?? 0;

  const beginStroke = (event: CanvasEvent, pointerId: number): boolean => {
    if (!canDraw || activePointerRef.current !== null) return false;
    event.preventDefault();
    activePointerRef.current = pointerId;
    const point = pointFromEvent(event);
    liveRef.current = [point];
    setLivePoints([point]);
    setDragging(true);
    return true;
  };

  const extendStroke = (event: CanvasEvent): void => {
    if (!canDraw || activePointerRef.current === null) return;
    event.preventDefault();
    const next = [...liveRef.current, pointFromEvent(event)];
    liveRef.current = next;
    setLivePoints(next);
  };

  const endStroke = (): void => {
    activePointerRef.current = null;
    sourceRef.current = null;
    const points = liveRef.current;
    liveRef.current = [];
    setLivePoints([]);
    setDragging(false);
    if (canDraw && points.length > 0) {
      onStrokeComplete?.(downsample(points));
    }
  };

  const handlePointerDown = (
    event: ReactPointerEvent<SVGSVGElement>,
  ): void => {
    if (sourceRef.current !== null || activePointerRef.current !== null) return;
    const pointerId = pointerIdOf(event);
    if (!beginStroke(event, pointerId)) return;
    sourceRef.current = 'pointer';
    try {
      event.currentTarget.setPointerCapture?.(pointerId);
    } catch {
      // jsdom and older browsers may not implement pointer capture.
    }
  };

  const handlePointerMove = (
    event: ReactPointerEvent<SVGSVGElement>,
  ): void => {
    if (sourceRef.current !== 'pointer') return;
    if (activePointerRef.current !== pointerIdOf(event)) return;
    extendStroke(event);
  };

  const finishPointer = (event: ReactPointerEvent<SVGSVGElement>): void => {
    if (sourceRef.current !== 'pointer') return;
    if (activePointerRef.current !== pointerIdOf(event)) return;
    endStroke();
  };

  const handleMouseDown = (event: ReactMouseEvent<SVGSVGElement>): void => {
    if (sourceRef.current !== null || activePointerRef.current !== null) return;
    if (!beginStroke(event, -1)) return;
    sourceRef.current = 'mouse';
  };

  const handleMouseMove = (event: ReactMouseEvent<SVGSVGElement>): void => {
    if (sourceRef.current !== 'mouse' || activePointerRef.current !== -1) return;
    extendStroke(event);
  };

  const handleMouseUp = (): void => {
    if (sourceRef.current !== 'mouse' || activePointerRef.current !== -1) return;
    endStroke();
  };

  const rendered: RenderedStroke[] = [];
  strokes.forEach((stroke, index) => {
    rendered.push({
      key: `stroke-${index}`,
      playerId: stroke.playerId,
      points: stroke.points.map((point) => [point[0], point[1]] as [number, number]),
      pending: false,
    });
  });
  if (pending !== null) {
    rendered.push({
      key: 'pending',
      playerId: pending.playerId,
      points: pending.points,
      pending: true,
    });
  }
  if (livePoints.length > 0) {
    rendered.push({
      key: 'live',
      playerId: activePlayerId ?? '__live',
      points: livePoints,
      pending: true,
    });
  }

  const classes = `drawing-canvas${dragging ? ' drag' : ''}${canDraw ? ' interactive' : ' readonly'}${className ? ` ${className}` : ''}`;

  return (
    <div className="drawing-canvas-wrap">
      <svg
        className={classes}
        viewBox="0 0 1 1"
        role="img"
        aria-label="Lienzo de dibujo"
        preserveAspectRatio="xMidYMid meet"
        onPointerDown={handlePointerDown}
        onPointerMove={handlePointerMove}
        onPointerUp={finishPointer}
        onPointerCancel={finishPointer}
        onMouseDown={handleMouseDown}
        onMouseMove={handleMouseMove}
        onMouseUp={handleMouseUp}
      >
        {rendered.map((stroke) => (
          <StrokeShape
            key={stroke.key}
            stroke={stroke}
            color={strokeColorFor(
              stroke.playerId,
              order ?? (activePlayerId !== null ? [activePlayerId] : undefined),
              players,
            )}
          />
        ))}
      </svg>
    </div>
  );
}
