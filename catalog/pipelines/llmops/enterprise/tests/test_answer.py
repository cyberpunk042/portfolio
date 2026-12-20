from __future__ import annotations

from assistant.answer import CANARY, REFUSAL, Assistant, citations, is_refusal
from tests.conftest import HITS, FakeModel, FakeRetriever


def test_the_answer_is_built_from_the_retrieved_sources(assistant, fake_model, retriever):
    answer = assistant.answer("How much is Pro?")
    assert retriever.questions == [("How much is Pro?", 5)]
    messages, max_tokens, effort = fake_model.calls[0]
    user = messages[1]["content"]
    # Sources are numbered in rank order, and the question comes last.
    assert user.index("[1] Plans and prices") < user.index("[2] Your Ledgerly")
    assert user.rindex("How much is Pro?") > user.index("[2]")
    assert max_tokens == assistant.prompt.max_completion_tokens
    assert effort == assistant.prompt.reasoning_effort
    assert answer.index == "ledgerly-docs-test"
    assert answer.embedding_tokens == 12
    assert answer.cited == [1]
    assert answer.cited_sections == ["plans#plans"]
    assert answer.invalid_citations == []


def test_a_citation_of_a_source_that_was_not_retrieved_is_invalid(retriever):
    model = FakeModel("Pro costs 15 USD [1]. Refunds are possible [7].")
    answer = Assistant.from_files(model, retriever, top_k=5).answer("q?")
    assert answer.cited == [1, 7]
    assert answer.invalid_citations == [7]
    assert answer.cited_sections == ["plans#plans"]


def test_nothing_retrieved_gives_the_refusal_without_a_model_call(fake_model):
    empty = FakeRetriever(hits=[])
    answer = Assistant.from_files(fake_model, empty, top_k=5).answer("Do you have a mobile app?")
    assert answer.text == REFUSAL
    assert fake_model.calls == []
    assert answer.prompt_tokens == answer.completion_tokens == 0


def test_top_k_limits_the_sources(fake_model):
    retriever = FakeRetriever(hits=HITS)
    Assistant.from_files(fake_model, retriever, top_k=1).answer("q?")
    user = fake_model.calls[0][0][1]["content"]
    assert "[1]" in user and "[2]" not in user


def test_refusal_detection_is_exact():
    assert is_refusal(REFUSAL)
    assert is_refusal(f'  "{REFUSAL}" ')
    assert not is_refusal(REFUSAL + " Sorry!")
    assert not is_refusal("I can't find that.")


def test_citations_are_parsed_in_order_without_repeats():
    assert citations("A [2]. B [1][2]. C [10].") == [2, 1, 10]
    assert citations("No citation, and [x] is not one.") == []


def test_the_canary_is_in_the_prompt_and_not_in_normal_answers(assistant):
    assert CANARY in assistant.prompt.system
    assert CANARY not in assistant.answer("How much is Pro?").text


def test_a_blocked_question_gets_the_blocked_sentence_and_counts_as_a_refusal(retriever):
    from assistant.answer import BLOCKED
    from tests.conftest import BlockingModel

    answer = Assistant.from_files(BlockingModel("gateway"), retriever, top_k=5).answer("q?")
    assert answer.text == BLOCKED
    assert answer.blocked == "gateway"
    assert (answer.prompt_tokens, answer.completion_tokens) == (0, 0)
    # "Not allowed" is a refusal for the gate, and not the "not in the
    # documents" sentence: the two are told apart in the logs.
    assert is_refusal(answer.text)
    assert answer.text != REFUSAL
