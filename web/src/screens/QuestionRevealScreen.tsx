import { ChevronRightIcon, ClockIcon, QuestionIcon } from '../components/icons';
import type { RoomView } from '../state/roomState';

interface QuestionRevealScreenProps {
  view: RoomView;
  onNextAnswer: () => void;
}

export function QuestionRevealScreen({ view, onNextAnswer }: QuestionRevealScreenProps) {
  const question = view.phase.citizenQuestion ?? '';

  return (
    <div className="screen question-reveal-screen">
      <div className="section-head">
        <p className="kicker">
          <ClockIcon className="kicker-icon" />
          RONDA {view.phase.round} DE {view.phase.totalRounds}
        </p>
        <p className="muted">Se revela la pregunta</p>
      </div>

      <div className="question-reveal">
        <p className="kicker sticker accent-text">
          <QuestionIcon className="kicker-icon" />
          LA PREGUNTA ERA
        </p>
        <p className="question-reveal-text">{question}</p>
      </div>

      {view.isHost ? (
        <div className="footer-actions">
          <button type="button" className="pill-btn expand" onClick={onNextAnswer}>
            <ChevronRightIcon />
            Ir a votar
          </button>
        </div>
      ) : (
        <p className="muted center waiting-line">
          Esperando que el anfitrión abra la votación…
        </p>
      )}
    </div>
  );
}
