$(document).ready(function () {
    // Only run on biblio detail page
    var biblio_id = $('input[type="hidden"][name="bib"]').val();
    if (!biblio_id) return;

    // Inject the Publish button
    $("#toolbar").append(
        '<div class="btn-group">' +
        '<a class="btn btn-default" id="sword-publish-btn">' +
        '<i class="fa fa-upload"></i> Publish</a></div>'
    );

    // Inject the modal HTML
    $("body").append(
        '<div id="sword-modal" class="sword-modal-overlay" style="display:none">' +
        '  <div class="sword-modal-content">' +
        '    <div class="sword-modal-header">' +
        '      <h3>Publish to Repository</h3>' +
        '      <button type="button" class="sword-modal-close">&times;</button>' +
        '    </div>' +
        '    <div class="sword-modal-body">' +
        '      <div id="sword-step-1" class="sword-step">' +
        '        <label for="sword-target-select">Select target repository:</label>' +
        '        <select id="sword-target-select" class="form-control">' +
        '          <option value="">-- Select --</option>' +
        '        </select>' +
        '      </div>' +
        '      <div id="sword-step-2" class="sword-step" style="display:none">' +
        '        <label>Select collection:</label>' +
        '        <div id="sword-collections-tree"></div>' +
        '      </div>' +
        '      <div id="sword-step-3" class="sword-step" style="display:none">' +
        '        <p><strong>Target:</strong> <span id="sword-selected-target-name"></span></p>' +
        '        <p><strong>Collection:</strong> <span id="sword-selected-collection-name"></span></p>' +
        '        <label for="sword-file-input">Upload file(s):</label>' +
        '        <input type="file" id="sword-file-input" class="form-control" multiple />' +
        '        <br/>' +
        '        <button id="sword-submit-btn" class="btn btn-primary">' +
        '          <i class="fa fa-paper-plane"></i> Deposit' +
        '        </button>' +
        '      </div>' +
        '      <div id="sword-step-result" class="sword-step" style="display:none">' +
        '        <div id="sword-result-content"></div>' +
        '      </div>' +
        '      <div id="sword-loading" style="display:none">' +
        '        <i class="fa fa-spinner fa-spin"></i> Loading...' +
        '      </div>' +
        '    </div>' +
        '  </div>' +
        '</div>'
    );

    var state = {
        target_id: null,
        target_name: null,
        collection_iri: null,
        collection_name: null
    };

    // Open modal
    $("#sword-publish-btn").on("click", function () {
        resetModal();
        $("#sword-modal").show();
        loadTargets();
    });

    // Close modal
    $(".sword-modal-close").on("click", function () {
        $("#sword-modal").hide();
    });

    // Close on overlay click
    $("#sword-modal").on("click", function (e) {
        if ($(e.target).hasClass("sword-modal-overlay")) {
            $("#sword-modal").hide();
        }
    });

    // Target selected
    $("#sword-target-select").on("change", function () {
        var selected = $(this).find(":selected");
        state.target_id = selected.val();
        state.target_name = selected.text();

        if (state.target_id) {
            loadCollections(state.target_id);
        }
    });

    // Submit deposit
    $("#sword-submit-btn").on("click", function () {
        submitDeposit();
    });

    function resetModal() {
        state = { target_id: null, target_name: null, collection_iri: null, collection_name: null };
        $("#sword-target-select").val("");
        $(".sword-step").hide();
        $("#sword-step-1").show();
        $("#sword-loading").hide();
        $("#sword-file-input").val("");
    }

    function loadTargets() {
        showLoading();
        $.ajax({
            url: "/api/v1/contrib/sword/targets",
            method: "GET",
            success: function (data) {
                hideLoading();
                var select = $("#sword-target-select");
                select.find("option:not(:first)").remove();
                $.each(data, function (i, target) {
                    select.append(
                        $("<option>").val(target.id).text(target.name + " (" + target.type + ")")
                    );
                });
            },
            error: function () {
                hideLoading();
                showError("Failed to load targets. Check plugin configuration.");
            }
        });
    }

    function loadCollections(target_id) {
        showLoading();
        $("#sword-step-2").hide();
        $.ajax({
            url: "/api/v1/contrib/sword/targets/" + encodeURIComponent(target_id) + "/collections",
            method: "GET",
            success: function (workspaces) {
                hideLoading();
                var tree = $("#sword-collections-tree");
                tree.empty();

                $.each(workspaces, function (i, ws) {
                    var wsDiv = $("<div>").addClass("sword-workspace");
                    wsDiv.append($("<strong>").text(ws.title));

                    var list = $("<ul>").addClass("sword-collection-list");
                    $.each(ws.collections, function (j, col) {
                        var item = $("<li>");
                        var link = $("<a>")
                            .attr("href", "#")
                            .text(col.title)
                            .data("href", col.href)
                            .data("title", col.title);

                        if (col.abstract) {
                            link.attr("title", col.abstract);
                        }

                        link.on("click", function (e) {
                            e.preventDefault();
                            state.collection_iri = $(this).data("href");
                            state.collection_name = $(this).data("title");
                            $(".sword-collection-list a").removeClass("selected");
                            $(this).addClass("selected");
                            showStep3();
                        });

                        item.append(link);

                        // Show sub-service indicator
                        if (col.sub_services && col.sub_services.length) {
                            item.append(
                                $("<span>").addClass("sword-sub-indicator").text(
                                    " (" + col.sub_services.length + " sub-collections)"
                                )
                            );
                        }

                        list.append(item);
                    });

                    wsDiv.append(list);
                    tree.append(wsDiv);
                });

                $("#sword-step-2").show();
            },
            error: function () {
                hideLoading();
                showError("Failed to fetch collections from the target server.");
            }
        });
    }

    function showStep3() {
        $("#sword-selected-target-name").text(state.target_name);
        $("#sword-selected-collection-name").text(state.collection_name);
        $("#sword-step-3").show();
    }

    function submitDeposit() {
        var formData = new FormData();
        formData.append("target_id", state.target_id);
        formData.append("collection_iri", state.collection_iri);

        var files = $("#sword-file-input")[0].files;
        for (var i = 0; i < files.length; i++) {
            formData.append("file", files[i]);
        }

        showLoading();
        $("#sword-step-3").hide();

        $.ajax({
            url: "/api/v1/contrib/sword/biblios/" + biblio_id + "/publish",
            method: "POST",
            data: formData,
            processData: false,
            contentType: false,
            success: function (receipt) {
                hideLoading();
                var html = '<div class="alert alert-success">' +
                    '<h4><i class="fa fa-check"></i> Deposit successful</h4>' +
                    '<p><strong>Status:</strong> ' + receipt.status + '</p>';

                if (receipt.title) {
                    html += '<p><strong>Title:</strong> ' + receipt.title + '</p>';
                }
                if (receipt.treatment) {
                    html += '<p><strong>Treatment:</strong> ' + receipt.treatment + '</p>';
                }
                if (receipt.alternate_url) {
                    html += '<p><a href="' + receipt.alternate_url + '" target="_blank">View in repository</a></p>';
                }

                html += '</div>';
                $("#sword-result-content").html(html);
                $("#sword-step-result").show();
            },
            error: function (xhr) {
                hideLoading();
                var msg = "Deposit failed.";
                try {
                    var err = JSON.parse(xhr.responseText);
                    msg = err.error || msg;
                } catch (e) {}
                showError(msg);
                $("#sword-step-3").show();
            }
        });
    }

    function showLoading() {
        $("#sword-loading").show();
    }

    function hideLoading() {
        $("#sword-loading").hide();
    }

    function showError(msg) {
        $("#sword-result-content").html(
            '<div class="alert alert-danger">' +
            '<i class="fa fa-exclamation-triangle"></i> ' + msg +
            '</div>'
        );
        $("#sword-step-result").show();
    }
});
